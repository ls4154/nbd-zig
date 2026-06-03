const std = @import("std");

const constants = @import("../proto/constants.zig");
const handshake = @import("../proto/handshake.zig");
const option = @import("../proto/option.zig");
const storage = @import("../storage/storage.zig");
const transmission = @import("../proto/transmission.zig");
const export_mod = @import("export.zig");

const max_option_payload_bytes: u32 = 64 * 1024;
const io_chunk_len: usize = 16 * 1024;
const net = std.Io.net;

pub const Error = error{
    SoftDisconnect,
    InvalidClientFlags,
    InvalidExportName,
    RequestLengthTooLarge,
    ReadFailedAfterReply,
} || std.Io.Reader.Error || std.Io.Writer.Error || handshake.Error || option.DecodeError || transmission.DecodeError || option.PayloadLengthError || transmission.PayloadLengthError || storage.Error;

const Negotiated = struct {
    client_flags: u32,
};

pub fn handle(io: std.Io, stream: net.Stream, export_info: export_mod.Export, device: storage.Device) Error!void {
    var read_buffer: [io_chunk_len]u8 = undefined;
    var stream_reader = stream.reader(io, &read_buffer);

    var write_buffer: [0]u8 = .{};
    var stream_writer = stream.writer(io, &write_buffer);

    _ = try negotiate(&stream_reader.interface, &stream_writer.interface, export_info);
    try transmissionLoop(&stream_reader.interface, &stream_writer.interface, export_info, device);
}

fn negotiate(reader: *std.Io.Reader, writer: *std.Io.Writer, export_info: export_mod.Export) Error!Negotiated {
    const server_flags = constants.handshake_flags.fixed_newstyle | constants.handshake_flags.no_zeroes;

    var greeting: [handshake.server_greeting_len]u8 = undefined;
    try handshake.encodeServerGreeting(&greeting, server_flags);
    try writer.writeAll(&greeting);

    var client_flags_buf: [4]u8 = undefined;
    try readExact(reader, &client_flags_buf);
    const client_flags = try handshake.decodeClientFlags(&client_flags_buf);
    try handshake.validateClientFlags(client_flags, server_flags);

    var option_header_buf: [option.RequestHeader.wire_len]u8 = undefined;
    while (true) {
        try readExact(reader, &option_header_buf);
        const request = try option.RequestHeader.decode(&option_header_buf);

        switch (request.option) {
            .export_name => {
                try readAndValidateExportName(reader, request, export_info);

                const include_zeroes = (client_flags & constants.client_flags.no_zeroes) == 0;
                var response: [handshake.export_name_response_zeroed_len]u8 = undefined;
                const response_len = try handshake.encodeExportNameResponse(
                    &response,
                    export_info.size,
                    export_info.transmission_flags,
                    include_zeroes,
                );
                try writer.writeAll(response[0..response_len]);
                return .{ .client_flags = client_flags };
            },
            .abort => {
                try discardOptionPayload(reader, request);
                try sendOptionReply(writer, request.option, .ack);
                return error.SoftDisconnect;
            },
            else => {
                try discardOptionPayload(reader, request);
                try sendOptionReply(writer, request.option, .err_unsup);
            },
        }
    }
}

fn readAndValidateExportName(reader: *std.Io.Reader, request: option.RequestHeader, export_info: export_mod.Export) Error!void {
    try request.validatePayloadLenAtMost(constants.string_max_bytes);

    var name_buf: [constants.string_max_bytes]u8 = undefined;
    const len = try request.payloadLen();
    const name = name_buf[0..len];
    try readExact(reader, name);

    if (std.mem.indexOfScalar(u8, name, 0) != null) return error.InvalidExportName;
    if (!std.mem.eql(u8, export_info.name, name)) return error.InvalidExportName;
}

fn discardOptionPayload(reader: *std.Io.Reader, request: option.RequestHeader) Error!void {
    try request.validatePayloadLenAtMost(max_option_payload_bytes);
    try reader.discardAll(try request.payloadLen());
}

fn sendOptionReply(writer: *std.Io.Writer, request_option: constants.Option, reply_type: constants.OptionReply) Error!void {
    var response: [option.ReplyHeader.wire_len]u8 = undefined;
    try (option.ReplyHeader{
        .option = request_option,
        .reply_type = reply_type,
        .length = 0,
    }).encode(&response);
    try writer.writeAll(&response);
}

fn transmissionLoop(reader: *std.Io.Reader, writer: *std.Io.Writer, export_info: export_mod.Export, device: storage.Device) Error!void {
    var header_buf: [transmission.RequestHeader.wire_len]u8 = undefined;

    while (true) {
        try readExact(reader, &header_buf);
        const request = try transmission.RequestHeader.decode(&header_buf);

        switch (request.command) {
            .read => try handleRead(writer, export_info, device, request),
            .write => try handleWrite(reader, writer, export_info, device, request),
            .disc => return,
            .flush => try handleFlush(writer, device, request),
            else => try sendSimpleReply(writer, .{
                .reply_error = .einval,
                .cookie = request.cookie,
            }),
        }
    }
}

fn handleRead(writer: *std.Io.Writer, export_info: export_mod.Export, device: storage.Device, request: transmission.RequestHeader) Error!void {
    if (request.command_flags != 0) {
        try sendSimpleReply(writer, .{ .reply_error = .einval, .cookie = request.cookie });
        return;
    }

    if (!storage.containsRangeU32(export_info.size, request.offset, request.length)) {
        try sendSimpleReply(writer, .{ .reply_error = .einval, .cookie = request.cookie });
        return;
    }

    const total_len = std.math.cast(usize, request.length) orelse {
        try sendSimpleReply(writer, .{ .reply_error = .eoverflow, .cookie = request.cookie });
        return;
    };

    // With simple replies, any storage read failure after an OK header requires
    // a hard disconnect. Current in-tree storage devices are infallible after
    // this range check; fallible storage should pre-buffer or use structured replies.
    try sendSimpleReply(writer, .{ .reply_error = .ok, .cookie = request.cookie });

    var remaining = total_len;
    var offset = request.offset;
    var buf: [io_chunk_len]u8 = undefined;
    while (remaining > 0) {
        const chunk_len = @min(remaining, buf.len);
        const chunk = buf[0..chunk_len];
        device.read(offset, chunk) catch return error.ReadFailedAfterReply;
        try writer.writeAll(chunk);
        remaining -= chunk_len;
        offset += @intCast(chunk_len);
    }
}

fn handleWrite(reader: *std.Io.Reader, writer: *std.Io.Writer, export_info: export_mod.Export, device: storage.Device, request: transmission.RequestHeader) Error!void {
    // If this cast fails, the payload length is unknown for this target and the
    // stream cannot be kept synchronized; hard disconnect is the only safe path.
    const payload_len = std.math.cast(usize, request.length) orelse return error.RequestLengthTooLarge;

    if (request.command_flags != 0) {
        try reader.discardAll(payload_len);
        try sendSimpleReply(writer, .{ .reply_error = .einval, .cookie = request.cookie });
        return;
    }

    if (device.isReadOnly()) {
        try reader.discardAll(payload_len);
        try sendSimpleReply(writer, .{ .reply_error = .eperm, .cookie = request.cookie });
        return;
    }

    // NBD recommends EINVAL for reads past EOF, but ENOSPC for writes past EOF.
    if (!storage.containsRangeU32(export_info.size, request.offset, request.length)) {
        try reader.discardAll(payload_len);
        try sendSimpleReply(writer, .{ .reply_error = .enospc, .cookie = request.cookie });
        return;
    }

    var reply_error = constants.ReplyError.ok;
    var remaining = payload_len;
    var offset = request.offset;
    var buf: [io_chunk_len]u8 = undefined;
    while (remaining > 0) {
        const chunk_len = @min(remaining, buf.len);
        const chunk = buf[0..chunk_len];
        try readExact(reader, chunk);

        if (reply_error == .ok) {
            device.write(offset, chunk) catch |err| {
                reply_error = mapWriteError(err);
            };
        }

        remaining -= chunk_len;
        offset += @intCast(chunk_len);
    }

    try sendSimpleReply(writer, .{
        .reply_error = reply_error,
        .cookie = request.cookie,
    });
}

fn handleFlush(writer: *std.Io.Writer, device: storage.Device, request: transmission.RequestHeader) Error!void {
    if (request.command_flags != 0 or request.offset != 0 or request.length != 0) {
        try sendSimpleReply(writer, .{ .reply_error = .einval, .cookie = request.cookie });
        return;
    }

    device.flush() catch {
        try sendSimpleReply(writer, .{ .reply_error = .eio, .cookie = request.cookie });
        return;
    };

    try sendSimpleReply(writer, .{
        .reply_error = .ok,
        .cookie = request.cookie,
    });
}

fn sendSimpleReply(writer: *std.Io.Writer, reply: transmission.SimpleReplyHeader) Error!void {
    var response: [transmission.SimpleReplyHeader.wire_len]u8 = undefined;
    try reply.encode(&response);
    try writer.writeAll(&response);
}

fn readExact(reader: *std.Io.Reader, out: []u8) Error!void {
    try reader.readSliceAll(out);
}

fn mapWriteError(err: storage.Error) constants.ReplyError {
    return switch (err) {
        error.OutOfRange => .enospc,
        error.ReadOnly => .eperm,
        error.InputOutput => .eio,
    };
}
