const std = @import("std");

const config_mod = @import("config.zig");
const connection = @import("connection.zig");
const constants = @import("../proto/constants.zig");
const export_mod = @import("export.zig");
const file_storage = @import("../storage/file.zig");
const memory = @import("../storage/memory.zig");
const storage = @import("../storage/storage.zig");

pub fn run(config: config_mod.Config, allocator: std.mem.Allocator) !void {
    if (config.file_path == null) return runMemory(config, allocator);

    return runFile(config, config.file_path.?);
}

fn runFile(config: config_mod.Config, path: []const u8) !void {
    var file_device = file_storage.Device.init(path, config.read_only) catch |err| {
        std.debug.print("failed to open storage file '{s}': {s}\n", .{ path, @errorName(err) });
        return err;
    };
    defer file_device.deinit();

    const device = file_device.storageDevice();
    try runWithStorage(config.listen_address, finalizeExport(config.export_info, device), device);
}

fn runMemory(config: config_mod.Config, allocator: std.mem.Allocator) !void {
    var memory_device = try memory.Device.init(allocator, config.export_info.size, config.read_only);
    defer memory_device.deinit();

    const device = memory_device.storageDevice();
    try runWithStorage(config.listen_address, finalizeExport(config.export_info, device), device);
}

fn finalizeExport(export_info: export_mod.Export, device: storage.Device) export_mod.Export {
    var finalized = export_info;
    finalized.size = device.size();
    return finalized;
}

fn runWithStorage(listen_address: std.net.Address, export_info: export_mod.Export, device: storage.Device) !void {
    const capabilities = connection.Capabilities{
        .transmission_flags = transmissionFlags(device.isReadOnly()),
    };

    var listener = try listen_address.listen(.{
        .reuse_address = true,
    });
    defer listener.deinit();

    std.debug.print("nbd listening on {f}, export size {} bytes, writable {}\n", .{
        listener.listen_address,
        export_info.size,
        !device.isReadOnly(),
    });

    while (true) {
        var accepted = try listener.accept();
        defer accepted.stream.close();

        connection.handle(accepted.stream, export_info, device, capabilities) catch |err| {
            switch (err) {
                error.SoftDisconnect => {},
                else => std.debug.print("nbd connection from {f} ended with {s}\n", .{
                    accepted.address,
                    @errorName(err),
                }),
            }
        };
    }
}

fn transmissionFlags(read_only: bool) u16 {
    var flags = constants.transmission_flags.has_flags;
    if (read_only) flags |= constants.transmission_flags.read_only;
    return flags;
}
