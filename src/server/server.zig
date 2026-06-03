const std = @import("std");

const config_mod = @import("config.zig");
const connection = @import("connection.zig");
const constants = @import("../proto/constants.zig");
const export_mod = @import("export.zig");
const file_storage = @import("../storage/file.zig");
const storage = @import("../storage/storage.zig");
const net = std.Io.net;

pub fn run(io: std.Io, config: config_mod.Config) !void {
    var file_device = file_storage.Device.init(io, config.file_path, config.read_only) catch |err| {
        std.debug.print("failed to open storage file '{s}': {s}\n", .{ config.file_path, @errorName(err) });
        return err;
    };
    defer file_device.deinit();

    const device = file_device.storageDevice();
    try runWithStorage(io, config.listen_address, makeExport(config.export_name, device), device);
}

fn makeExport(name: []const u8, device: storage.Device) export_mod.Export {
    return .{
        .name = name,
        .size = device.size(),
        .transmission_flags = transmissionFlags(device.isReadOnly()),
    };
}

fn runWithStorage(io: std.Io, listen_address: net.IpAddress, export_info: export_mod.Export, device: storage.Device) !void {
    var listener = try listen_address.listen(io, .{
        .reuse_address = true,
    });
    defer listener.deinit(io);

    std.debug.print("nbd listening on {f}, export size {} bytes, writable {}\n", .{
        listener.socket.address,
        export_info.size,
        !device.isReadOnly(),
    });

    while (true) {
        var stream = try listener.accept(io);
        {
            defer stream.close(io);

            std.debug.print("nbd connection from {f} started\n", .{stream.socket.address});
            connection.handle(io, stream, export_info, device) catch |err| {
                switch (err) {
                    error.SoftDisconnect => {},
                    else => std.debug.print("nbd connection from {f} ended with {s}\n", .{
                        stream.socket.address,
                        @errorName(err),
                    }),
                }
            };
        }
    }
}

fn transmissionFlags(read_only: bool) u16 {
    var flags = constants.transmission_flags.has_flags | constants.transmission_flags.send_flush;
    if (read_only) flags |= constants.transmission_flags.read_only;
    return flags;
}

test "transmission flags advertise flush" {
    const writable = transmissionFlags(false);
    try std.testing.expect((writable & constants.transmission_flags.has_flags) != 0);
    try std.testing.expect((writable & constants.transmission_flags.send_flush) != 0);
    try std.testing.expect((writable & constants.transmission_flags.read_only) == 0);

    const read_only = transmissionFlags(true);
    try std.testing.expect((read_only & constants.transmission_flags.has_flags) != 0);
    try std.testing.expect((read_only & constants.transmission_flags.send_flush) != 0);
    try std.testing.expect((read_only & constants.transmission_flags.read_only) != 0);
}
