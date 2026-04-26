const std = @import("std");

pub const Error = error{
    ShortBuffer,
};

fn byteLen(comptime T: type) comptime_int {
    return @divExact(@typeInfo(T).int.bits, 8);
}

pub fn read(comptime T: type, bytes: []const u8) Error!T {
    const len = byteLen(T);
    if (bytes.len < len) return error.ShortBuffer;
    return std.mem.readInt(T, bytes[0..len], .big);
}

pub fn write(comptime T: type, out: []u8, value: T) Error!void {
    const len = byteLen(T);
    if (out.len < len) return error.ShortBuffer;
    std.mem.writeInt(T, out[0..len], value, .big);
}

pub fn readU16(bytes: []const u8) Error!u16 {
    return read(u16, bytes);
}

pub fn readU32(bytes: []const u8) Error!u32 {
    return read(u32, bytes);
}

pub fn readU64(bytes: []const u8) Error!u64 {
    return read(u64, bytes);
}

pub fn writeU16(out: []u8, value: u16) Error!void {
    try write(u16, out, value);
}

pub fn writeU32(out: []u8, value: u32) Error!void {
    try write(u32, out, value);
}

pub fn writeU64(out: []u8, value: u64) Error!void {
    try write(u64, out, value);
}

test "read big-endian integers" {
    try std.testing.expectEqual(@as(u16, 0x1234), try readU16(&.{ 0x12, 0x34 }));
    try std.testing.expectEqual(@as(u32, 0x12345678), try readU32(&.{ 0x12, 0x34, 0x56, 0x78 }));
    try std.testing.expectEqual(
        @as(u64, 0x123456789abcdef0),
        try readU64(&.{ 0x12, 0x34, 0x56, 0x78, 0x9a, 0xbc, 0xde, 0xf0 }),
    );
}

test "write big-endian integers" {
    var buf: [8]u8 = undefined;
    try writeU16(buf[0..2], 0x1234);
    try std.testing.expectEqualSlices(u8, &.{ 0x12, 0x34 }, buf[0..2]);

    try writeU32(buf[0..4], 0x12345678);
    try std.testing.expectEqualSlices(u8, &.{ 0x12, 0x34, 0x56, 0x78 }, buf[0..4]);

    try writeU64(buf[0..8], 0x123456789abcdef0);
    try std.testing.expectEqualSlices(
        u8,
        &.{ 0x12, 0x34, 0x56, 0x78, 0x9a, 0xbc, 0xde, 0xf0 },
        buf[0..8],
    );
}

test "short buffers are rejected" {
    try std.testing.expectError(error.ShortBuffer, readU32(&.{ 0x12, 0x34 }));

    var buf: [1]u8 = undefined;
    try std.testing.expectError(error.ShortBuffer, writeU16(buf[0..], 0x1234));
}
