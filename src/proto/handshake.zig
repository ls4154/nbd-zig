const std = @import("std");

const constants = @import("constants.zig");
const endian = @import("endian.zig");

pub const Error = endian.Error || error{
    InvalidClientFlags,
};

pub const server_greeting_len: usize = 18;
pub const export_name_response_base_len: usize = 10;
pub const export_name_response_zeroed_len: usize = export_name_response_base_len + constants.export_name_zeroes_len;

pub fn encodeServerGreeting(out: []u8, flags: u16) endian.Error!void {
    if (out.len < server_greeting_len) return error.ShortBuffer;

    try endian.writeU64(out[0..8], constants.magic.init_passwd);
    try endian.writeU64(out[8..16], constants.magic.opts);
    try endian.writeU16(out[16..18], flags);
}

pub fn decodeClientFlags(bytes: []const u8) endian.Error!u32 {
    return endian.readU32(bytes);
}

pub fn validateClientFlags(client: u32, server: u16) Error!void {
    const supported = constants.client_flags.supportedForHandshake(server);
    if ((client & ~supported) != 0) return error.InvalidClientFlags;
}

pub fn encodeExportNameResponse(out: []u8, size: u64, transmission_flags: u16, include_zeroes: bool) endian.Error!usize {
    const needed = exportNameResponseLen(include_zeroes);
    if (out.len < needed) return error.ShortBuffer;

    try endian.writeU64(out[0..8], size);
    try endian.writeU16(out[8..10], transmission_flags);
    if (include_zeroes) {
        @memset(out[10..needed], 0);
    }
    return needed;
}

pub fn exportNameResponseLen(include_zeroes: bool) usize {
    return if (include_zeroes) export_name_response_zeroed_len else export_name_response_base_len;
}

test "encode fixed newstyle server greeting" {
    var buf: [server_greeting_len]u8 = undefined;
    try encodeServerGreeting(&buf, constants.handshake_flags.fixed_newstyle | constants.handshake_flags.no_zeroes);

    try std.testing.expectEqualSlices(u8, &.{
        0x4e, 0x42, 0x44, 0x4d, 0x41, 0x47, 0x49, 0x43,
        0x49, 0x48, 0x41, 0x56, 0x45, 0x4f, 0x50, 0x54,
        0x00, 0x03,
    }, &buf);
}

test "validate client flags against server capabilities" {
    try validateClientFlags(constants.client_flags.fixed_newstyle, constants.handshake_flags.fixed_newstyle);
    try validateClientFlags(
        constants.client_flags.fixed_newstyle | constants.client_flags.no_zeroes,
        constants.handshake_flags.fixed_newstyle | constants.handshake_flags.no_zeroes,
    );
    try std.testing.expectError(
        error.InvalidClientFlags,
        validateClientFlags(
            constants.client_flags.fixed_newstyle | constants.client_flags.no_zeroes,
            constants.handshake_flags.fixed_newstyle,
        ),
    );
}

test "encode export-name response with and without zero padding" {
    var buf: [export_name_response_zeroed_len]u8 = undefined;

    const short_len = try encodeExportNameResponse(&buf, 4096, constants.transmission_flags.has_flags, false);
    try std.testing.expectEqual(@as(usize, 10), short_len);
    try std.testing.expectEqualSlices(u8, &.{
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10, 0x00,
        0x00, 0x01,
    }, buf[0..short_len]);

    @memset(&buf, 0xff);
    const padded_len = try encodeExportNameResponse(&buf, 4096, constants.transmission_flags.has_flags, true);
    try std.testing.expectEqual(@as(usize, 134), padded_len);
    try std.testing.expectEqual(@as(usize, constants.export_name_zeroes_len), buf[10..padded_len].len);
    for (buf[10..padded_len]) |byte| {
        try std.testing.expectEqual(@as(u8, 0), byte);
    }
}
