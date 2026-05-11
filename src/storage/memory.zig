const std = @import("std");

const storage = @import("storage.zig");

pub const InitError = std.mem.Allocator.Error || error{
    SizeTooLarge,
};

pub const Device = struct {
    allocator: std.mem.Allocator,
    data: []u8,
    read_only: bool,

    pub fn init(allocator: std.mem.Allocator, size_bytes: u64, read_only: bool) InitError!Device {
        const len = std.math.cast(usize, size_bytes) orelse return error.SizeTooLarge;
        const data = try allocator.alloc(u8, len);
        @memset(data, 0);
        return .{
            .allocator = allocator,
            .data = data,
            .read_only = read_only,
        };
    }

    pub fn deinit(self: *Device) void {
        self.allocator.free(self.data);
        self.* = undefined;
    }

    pub fn size(self: *Device) u64 {
        return self.data.len;
    }

    pub fn read(self: *Device, offset: u64, out: []u8) storage.Error!void {
        if (!storage.containsRange(self.size(), offset, out.len)) return error.OutOfRange;
        const start: usize = @intCast(offset);
        @memcpy(out, self.data[start .. start + out.len]);
    }

    pub fn write(self: *Device, offset: u64, data: []const u8) storage.Error!void {
        if (self.read_only) return error.ReadOnly;
        if (!storage.containsRange(self.size(), offset, data.len)) return error.OutOfRange;
        const start: usize = @intCast(offset);
        @memcpy(self.data[start .. start + data.len], data);
    }

    pub fn flush(self: *Device) storage.Error!void {
        _ = self;
    }

    pub fn storageDevice(self: *Device) storage.Device {
        return .{
            .ptr = self,
            .vtable = &vtable,
        };
    }
};

const vtable = storage.VTable{
    .size = size,
    .is_read_only = isReadOnly,
    .read = read,
    .write = write,
    .flush = flush,
};

fn cast(ptr: *anyopaque) *Device {
    return @ptrCast(@alignCast(ptr));
}

fn size(ptr: *anyopaque) u64 {
    return cast(ptr).size();
}

fn isReadOnly(ptr: *anyopaque) bool {
    return cast(ptr).read_only;
}

fn read(ptr: *anyopaque, offset: u64, out: []u8) storage.Error!void {
    return cast(ptr).read(offset, out);
}

fn write(ptr: *anyopaque, offset: u64, data: []const u8) storage.Error!void {
    return cast(ptr).write(offset, data);
}

fn flush(ptr: *anyopaque) storage.Error!void {
    return cast(ptr).flush();
}

test "memory storage starts zeroed and reads written data" {
    var device = try Device.init(std.testing.allocator, 32, false);
    defer device.deinit();

    var buf = [_]u8{0xaa} ** 5;
    try device.read(4, &buf);
    try std.testing.expectEqualSlices(u8, &.{ 0, 0, 0, 0, 0 }, &buf);

    try device.write(6, "hello");
    @memset(&buf, 0xaa);
    try device.read(6, &buf);
    try std.testing.expectEqualSlices(u8, "hello", &buf);
}

test "memory storage rejects out-of-range access" {
    var device = try Device.init(std.testing.allocator, 8, false);
    defer device.deinit();

    var buf: [4]u8 = undefined;
    try device.read(4, &buf);
    try std.testing.expectError(error.OutOfRange, device.read(5, &buf));
    try std.testing.expectError(error.OutOfRange, device.write(5, "abcd"));
}

test "memory storage works through storage interface" {
    var memory = try Device.init(std.testing.allocator, 16, false);
    defer memory.deinit();

    const device = memory.storageDevice();
    try std.testing.expect(!device.isReadOnly());
    try std.testing.expectEqual(@as(u64, 16), device.size());

    try device.write(0, "zig");
    try device.flush();
    var buf: [3]u8 = undefined;
    try device.read(0, &buf);
    try std.testing.expectEqualSlices(u8, "zig", &buf);
}

test "memory storage can be read-only" {
    var memory = try Device.init(std.testing.allocator, 16, true);
    defer memory.deinit();

    const device = memory.storageDevice();
    try std.testing.expect(device.isReadOnly());
    try std.testing.expectError(error.ReadOnly, device.write(0, "x"));

    var buf = [_]u8{0xaa} ** 1;
    try device.read(0, &buf);
    try std.testing.expectEqual(@as(u8, 0), buf[0]);
}
