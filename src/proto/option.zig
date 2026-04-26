const std = @import("std");

const constants = @import("constants.zig");
const endian = @import("endian.zig");

pub const DecodeError = endian.Error || error{
    InvalidMagic,
};

pub const PayloadLengthError = error{
    PayloadTooLarge,
};

fn u32LenAsUsize(length: u32) PayloadLengthError!usize {
    return std.math.cast(usize, length) orelse error.PayloadTooLarge;
}

fn totalWireLen(header_len: usize, payload_len: u32) PayloadLengthError!usize {
    return std.math.add(usize, header_len, try u32LenAsUsize(payload_len)) catch error.PayloadTooLarge;
}

pub const RequestHeader = struct {
    pub const wire_len: usize = 16;

    option: constants.Option,
    length: u32,

    pub fn decode(bytes: []const u8) DecodeError!RequestHeader {
        if (bytes.len < wire_len) return error.ShortBuffer;
        const wire_magic = try endian.readU64(bytes[0..8]);
        if (wire_magic != constants.magic.opts) return error.InvalidMagic;

        return .{
            .option = @enumFromInt(try endian.readU32(bytes[8..12])),
            .length = try endian.readU32(bytes[12..16]),
        };
    }

    pub fn encode(self: RequestHeader, out: []u8) endian.Error!void {
        if (out.len < wire_len) return error.ShortBuffer;
        try endian.writeU64(out[0..8], constants.magic.opts);
        try endian.writeU32(out[8..12], @intFromEnum(self.option));
        try endian.writeU32(out[12..16], self.length);
    }

    pub fn payloadLen(self: RequestHeader) PayloadLengthError!usize {
        return u32LenAsUsize(self.length);
    }

    pub fn totalLen(self: RequestHeader) PayloadLengthError!usize {
        return totalWireLen(wire_len, self.length);
    }

    pub fn validatePayloadLenAtMost(self: RequestHeader, max_len: usize) PayloadLengthError!void {
        if (try self.payloadLen() > max_len) return error.PayloadTooLarge;
    }
};

pub const ReplyHeader = struct {
    pub const wire_len: usize = 20;

    option: constants.Option,
    reply_type: constants.OptionReply,
    length: u32,

    pub fn decode(bytes: []const u8) DecodeError!ReplyHeader {
        if (bytes.len < wire_len) return error.ShortBuffer;
        const wire_magic = try endian.readU64(bytes[0..8]);
        if (wire_magic != constants.magic.option_reply) return error.InvalidMagic;

        return .{
            .option = @enumFromInt(try endian.readU32(bytes[8..12])),
            .reply_type = @enumFromInt(try endian.readU32(bytes[12..16])),
            .length = try endian.readU32(bytes[16..20]),
        };
    }

    pub fn encode(self: ReplyHeader, out: []u8) endian.Error!void {
        if (out.len < wire_len) return error.ShortBuffer;
        try endian.writeU64(out[0..8], constants.magic.option_reply);
        try endian.writeU32(out[8..12], @intFromEnum(self.option));
        try endian.writeU32(out[12..16], @intFromEnum(self.reply_type));
        try endian.writeU32(out[16..20], self.length);
    }

    pub fn payloadLen(self: ReplyHeader) PayloadLengthError!usize {
        return u32LenAsUsize(self.length);
    }

    pub fn totalLen(self: ReplyHeader) PayloadLengthError!usize {
        return totalWireLen(wire_len, self.length);
    }

    pub fn validatePayloadLenAtMost(self: ReplyHeader, max_len: usize) PayloadLengthError!void {
        if (try self.payloadLen() > max_len) return error.PayloadTooLarge;
    }
};

test "decode option request header" {
    const bytes = [_]u8{
        0x49, 0x48, 0x41, 0x56, 0x45, 0x4f, 0x50, 0x54,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x03,
    };

    const header = try RequestHeader.decode(&bytes);
    try std.testing.expectEqual(constants.Option.export_name, header.option);
    try std.testing.expectEqual(@as(u32, 3), header.length);
}

test "encode option reply header" {
    var bytes: [ReplyHeader.wire_len]u8 = undefined;
    try (ReplyHeader{
        .option = .structured_reply,
        .reply_type = .ack,
        .length = 0,
    }).encode(&bytes);

    try std.testing.expectEqualSlices(u8, &.{
        0x00, 0x03, 0xe8, 0x89, 0x04, 0x55, 0x65, 0xa9,
        0x00, 0x00, 0x00, 0x08, 0x00, 0x00, 0x00, 0x01,
        0x00, 0x00, 0x00, 0x00,
    }, &bytes);

    const decoded = try ReplyHeader.decode(&bytes);
    try std.testing.expectEqual(constants.Option.structured_reply, decoded.option);
    try std.testing.expectEqual(constants.OptionReply.ack, decoded.reply_type);
    try std.testing.expectEqual(@as(u32, 0), decoded.length);
}

test "reject option headers with invalid magic or short buffers" {
    try std.testing.expectError(error.ShortBuffer, RequestHeader.decode(&.{0x49}));

    var bytes = [_]u8{0} ** RequestHeader.wire_len;
    try std.testing.expectError(error.InvalidMagic, RequestHeader.decode(&bytes));
}

test "option payload length helpers validate advertised length" {
    const export_name = RequestHeader{
        .option = .export_name,
        .length = @intCast(constants.string_max_bytes),
    };
    try std.testing.expectEqual(constants.string_max_bytes, try export_name.payloadLen());
    try std.testing.expectEqual(RequestHeader.wire_len + constants.string_max_bytes, try export_name.totalLen());
    try export_name.validatePayloadLenAtMost(constants.string_max_bytes);

    const too_large = RequestHeader{
        .option = .export_name,
        .length = @intCast(constants.string_max_bytes + 1),
    };
    try std.testing.expectError(error.PayloadTooLarge, too_large.validatePayloadLenAtMost(constants.string_max_bytes));
}
