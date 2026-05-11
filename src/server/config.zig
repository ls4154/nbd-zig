const std = @import("std");

pub const Config = struct {
    listen_address: std.net.Address,
    export_name: []const u8 = "",
    read_only: bool = false,
    file_path: []const u8,
};
