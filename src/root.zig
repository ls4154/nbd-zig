const std = @import("std");

pub const cli = @import("cli/args.zig");
pub const proto = @import("proto/mod.zig");
pub const server = @import("server/mod.zig");
pub const storage = @import("storage/mod.zig");

test {
    std.testing.refAllDecls(cli);
    std.testing.refAllDecls(proto);
    std.testing.refAllDecls(server);
    std.testing.refAllDecls(storage);
}
