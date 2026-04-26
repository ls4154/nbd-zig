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
    pub const wire_len: usize = 28;

    command_flags: u16,
    command: constants.Command,
    cookie: u64,
    offset: u64,
    length: u32,

    pub fn decode(bytes: []const u8) DecodeError!RequestHeader {
        if (bytes.len < wire_len) return error.ShortBuffer;
        const wire_magic = try endian.readU32(bytes[0..4]);
        if (wire_magic != constants.magic.request) return error.InvalidMagic;

        return .{
            .command_flags = try endian.readU16(bytes[4..6]),
            .command = @enumFromInt(try endian.readU16(bytes[6..8])),
            .cookie = try endian.readU64(bytes[8..16]),
            .offset = try endian.readU64(bytes[16..24]),
            .length = try endian.readU32(bytes[24..28]),
        };
    }

    pub fn encode(self: RequestHeader, out: []u8) endian.Error!void {
        if (out.len < wire_len) return error.ShortBuffer;
        try endian.writeU32(out[0..4], constants.magic.request);
        try endian.writeU16(out[4..6], self.command_flags);
        try endian.writeU16(out[6..8], @intFromEnum(self.command));
        try endian.writeU64(out[8..16], self.cookie);
        try endian.writeU64(out[16..24], self.offset);
        try endian.writeU32(out[24..28], self.length);
    }

    pub fn hasWritePayload(self: RequestHeader) bool {
        return self.command == .write;
    }

    pub fn payloadLen(self: RequestHeader) u32 {
        return if (self.hasWritePayload()) self.length else 0;
    }

    pub fn payloadLenAsUsize(self: RequestHeader) PayloadLengthError!usize {
        return u32LenAsUsize(self.payloadLen());
    }

    pub fn totalLen(self: RequestHeader) PayloadLengthError!usize {
        return totalWireLen(wire_len, self.payloadLen());
    }

    pub fn validatePayloadLenAtMost(self: RequestHeader, max_len: usize) PayloadLengthError!void {
        if (try self.payloadLenAsUsize() > max_len) return error.PayloadTooLarge;
    }
};

pub const SimpleReplyHeader = struct {
    pub const wire_len: usize = 16;

    reply_error: constants.ReplyError,
    cookie: u64,

    pub fn decode(bytes: []const u8) DecodeError!SimpleReplyHeader {
        if (bytes.len < wire_len) return error.ShortBuffer;
        const wire_magic = try endian.readU32(bytes[0..4]);
        if (wire_magic != constants.magic.simple_reply) return error.InvalidMagic;

        return .{
            .reply_error = @enumFromInt(try endian.readU32(bytes[4..8])),
            .cookie = try endian.readU64(bytes[8..16]),
        };
    }

    pub fn encode(self: SimpleReplyHeader, out: []u8) endian.Error!void {
        if (out.len < wire_len) return error.ShortBuffer;
        try endian.writeU32(out[0..4], constants.magic.simple_reply);
        try endian.writeU32(out[4..8], @intFromEnum(self.reply_error));
        try endian.writeU64(out[8..16], self.cookie);
    }
};

pub const StructuredReplyHeader = struct {
    pub const wire_len: usize = 20;

    flags: u16,
    reply_type: constants.StructuredReplyType,
    cookie: u64,
    length: u32,

    pub fn decode(bytes: []const u8) DecodeError!StructuredReplyHeader {
        if (bytes.len < wire_len) return error.ShortBuffer;
        const wire_magic = try endian.readU32(bytes[0..4]);
        if (wire_magic != constants.magic.structured_reply) return error.InvalidMagic;

        return .{
            .flags = try endian.readU16(bytes[4..6]),
            .reply_type = @enumFromInt(try endian.readU16(bytes[6..8])),
            .cookie = try endian.readU64(bytes[8..16]),
            .length = try endian.readU32(bytes[16..20]),
        };
    }

    pub fn encode(self: StructuredReplyHeader, out: []u8) endian.Error!void {
        if (out.len < wire_len) return error.ShortBuffer;
        try endian.writeU32(out[0..4], constants.magic.structured_reply);
        try endian.writeU16(out[4..6], self.flags);
        try endian.writeU16(out[6..8], @intFromEnum(self.reply_type));
        try endian.writeU64(out[8..16], self.cookie);
        try endian.writeU32(out[16..20], self.length);
    }

    pub fn payloadLen(self: StructuredReplyHeader) PayloadLengthError!usize {
        return u32LenAsUsize(self.length);
    }

    pub fn totalLen(self: StructuredReplyHeader) PayloadLengthError!usize {
        return totalWireLen(wire_len, self.length);
    }

    pub fn validatePayloadLenAtMost(self: StructuredReplyHeader, max_len: usize) PayloadLengthError!void {
        if (try self.payloadLen() > max_len) return error.PayloadTooLarge;
    }
};

test "decode request header" {
    const bytes = [_]u8{
        0x25, 0x60, 0x95, 0x13,
        0x00, 0x00, 0x00, 0x00,
        0x01, 0x23, 0x45, 0x67,
        0x89, 0xab, 0xcd, 0xef,
        0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x10, 0x00,
        0x00, 0x00, 0x02, 0x00,
    };

    const header = try RequestHeader.decode(&bytes);
    try std.testing.expectEqual(@as(u16, 0), header.command_flags);
    try std.testing.expectEqual(constants.Command.read, header.command);
    try std.testing.expectEqual(@as(u64, 0x0123456789abcdef), header.cookie);
    try std.testing.expectEqual(@as(u64, 4096), header.offset);
    try std.testing.expectEqual(@as(u32, 512), header.length);
    try std.testing.expect(!header.hasWritePayload());
    try std.testing.expectEqual(@as(u32, 0), header.payloadLen());
    try std.testing.expectEqual(RequestHeader.wire_len, try header.totalLen());
}

test "encode write request header" {
    var bytes: [RequestHeader.wire_len]u8 = undefined;
    const header = RequestHeader{
        .command_flags = constants.command_flags.fua,
        .command = .write,
        .cookie = 0xfedcba9876543210,
        .offset = 0x1000,
        .length = 0x200,
    };

    try header.encode(&bytes);
    try std.testing.expect(header.hasWritePayload());
    try std.testing.expectEqual(@as(u32, 0x200), header.payloadLen());
    try std.testing.expectEqual(RequestHeader.wire_len + 0x200, try header.totalLen());
    try std.testing.expectEqualSlices(u8, &.{
        0x25, 0x60, 0x95, 0x13,
        0x00, 0x01, 0x00, 0x01,
        0xfe, 0xdc, 0xba, 0x98,
        0x76, 0x54, 0x32, 0x10,
        0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x10, 0x00,
        0x00, 0x00, 0x02, 0x00,
    }, &bytes);
}

test "encode and decode simple reply header" {
    var bytes: [SimpleReplyHeader.wire_len]u8 = undefined;
    try (SimpleReplyHeader{
        .reply_error = .ok,
        .cookie = 0x0123456789abcdef,
    }).encode(&bytes);

    try std.testing.expectEqualSlices(u8, &.{
        0x67, 0x44, 0x66, 0x98,
        0x00, 0x00, 0x00, 0x00,
        0x01, 0x23, 0x45, 0x67,
        0x89, 0xab, 0xcd, 0xef,
    }, &bytes);

    const decoded = try SimpleReplyHeader.decode(&bytes);
    try std.testing.expectEqual(constants.ReplyError.ok, decoded.reply_error);
    try std.testing.expectEqual(@as(u64, 0x0123456789abcdef), decoded.cookie);
}

test "encode and decode structured reply header" {
    var bytes: [StructuredReplyHeader.wire_len]u8 = undefined;
    try (StructuredReplyHeader{
        .flags = constants.structured_reply_flags.done,
        .reply_type = .none,
        .cookie = 0x0123456789abcdef,
        .length = 0,
    }).encode(&bytes);

    try std.testing.expectEqualSlices(u8, &.{
        0x66, 0x8e, 0x33, 0xef,
        0x00, 0x01, 0x00, 0x00,
        0x01, 0x23, 0x45, 0x67,
        0x89, 0xab, 0xcd, 0xef,
        0x00, 0x00, 0x00, 0x00,
    }, &bytes);

    const decoded = try StructuredReplyHeader.decode(&bytes);
    try std.testing.expectEqual(constants.structured_reply_flags.done, decoded.flags);
    try std.testing.expectEqual(constants.StructuredReplyType.none, decoded.reply_type);
    try std.testing.expectEqual(@as(u32, 0), decoded.length);
}

test "reject transmission headers with invalid magic or short buffers" {
    try std.testing.expectError(error.ShortBuffer, RequestHeader.decode(&.{0x25}));

    var bytes = [_]u8{0} ** RequestHeader.wire_len;
    try std.testing.expectError(error.InvalidMagic, RequestHeader.decode(&bytes));
}

test "transmission payload length helpers validate advertised length" {
    const write = RequestHeader{
        .command_flags = 0,
        .command = .write,
        .cookie = 1,
        .offset = 0,
        .length = 512,
    };
    try write.validatePayloadLenAtMost(512);
    try std.testing.expectError(error.PayloadTooLarge, write.validatePayloadLenAtMost(511));

    const structured = StructuredReplyHeader{
        .flags = constants.structured_reply_flags.done,
        .reply_type = .offset_data,
        .cookie = 1,
        .length = 4096,
    };
    try std.testing.expectEqual(@as(usize, 4096), try structured.payloadLen());
    try std.testing.expectEqual(StructuredReplyHeader.wire_len + 4096, try structured.totalLen());
    try structured.validatePayloadLenAtMost(4096);
}
