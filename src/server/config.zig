const std = @import("std");

const export_mod = @import("export.zig");

pub const Config = struct {
    listen_address: std.net.Address,
    export_info: export_mod.Export,
    read_only: bool = false,
    file_path: ?[]const u8 = null,
};
