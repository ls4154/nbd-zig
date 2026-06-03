const std = @import("std");
const net = std.Io.net;

pub const Config = struct {
    listen_address: net.IpAddress,
    export_name: []const u8 = "",
    read_only: bool = false,
    file_path: []const u8,
};
