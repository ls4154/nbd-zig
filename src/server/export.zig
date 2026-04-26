const std = @import("std");

const constants = @import("../proto/constants.zig");

pub const Export = struct {
    name: []const u8 = "",
    size: u64,
    transmission_flags: u16 = constants.transmission_flags.has_flags | constants.transmission_flags.read_only,

    pub fn acceptsName(self: Export, requested: []const u8) bool {
        return std.mem.eql(u8, self.name, requested);
    }
};

test "default export accepts only an empty request" {
    const export_info = Export{ .size = 4096 };

    try std.testing.expect(export_info.acceptsName(""));
    try std.testing.expect(!export_info.acceptsName("default"));
}

test "named export accepts only matching request" {
    const export_info = Export{ .name = "disk", .size = 4096 };

    try std.testing.expect(!export_info.acceptsName(""));
    try std.testing.expect(export_info.acceptsName("disk"));
    try std.testing.expect(!export_info.acceptsName("other"));
}
