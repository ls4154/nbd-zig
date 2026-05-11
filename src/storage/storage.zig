const std = @import("std");

pub const Error = error{
    OutOfRange,
    ReadOnly,
    InputOutput,
};

pub const VTable = struct {
    size: *const fn (*anyopaque) u64,
    is_read_only: *const fn (*anyopaque) bool,
    read: *const fn (*anyopaque, offset: u64, out: []u8) Error!void,
    write: *const fn (*anyopaque, offset: u64, data: []const u8) Error!void,
    flush: *const fn (*anyopaque) Error!void,
};

pub const Device = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub fn size(self: Device) u64 {
        return self.vtable.size(self.ptr);
    }

    pub fn isReadOnly(self: Device) bool {
        return self.vtable.is_read_only(self.ptr);
    }

    pub fn read(self: Device, offset: u64, out: []u8) Error!void {
        return self.vtable.read(self.ptr, offset, out);
    }

    pub fn write(self: Device, offset: u64, data: []const u8) Error!void {
        return self.vtable.write(self.ptr, offset, data);
    }

    pub fn flush(self: Device) Error!void {
        return self.vtable.flush(self.ptr);
    }
};

pub fn containsRange(size_bytes: u64, offset: u64, len: usize) bool {
    const len_u64 = std.math.cast(u64, len) orelse return false;
    if (offset > size_bytes) return false;
    return len_u64 <= size_bytes - offset;
}

pub fn containsRangeU32(size_bytes: u64, offset: u64, len: u32) bool {
    if (offset > size_bytes) return false;
    return @as(u64, len) <= size_bytes - offset;
}

test "range helpers handle edges" {
    try std.testing.expect(containsRange(1024, 0, 1024));
    try std.testing.expect(containsRange(1024, 1024, 0));
    try std.testing.expect(!containsRange(1024, 1024, 1));
    try std.testing.expect(!containsRange(1024, 1025, 0));

    try std.testing.expect(containsRangeU32(1024, 1000, 24));
    try std.testing.expect(!containsRangeU32(1024, 1000, 25));
}
