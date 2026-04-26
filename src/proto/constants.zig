const std = @import("std");

pub const string_recommended_max_bytes: usize = 256;
pub const string_max_bytes: usize = 4096;
pub const export_name_zeroes_len: usize = 124;

pub const magic = struct {
    pub const init_passwd: u64 = 0x4e42444d41474943; // "NBDMAGIC"
    pub const cliserv: u64 = 0x00420281861253;
    pub const opts: u64 = 0x49484156454f5054; // "IHAVEOPT"
    pub const option_reply: u64 = 0x0003e889045565a9;
    pub const request: u32 = 0x25609513;
    pub const simple_reply: u32 = 0x67446698;
    pub const structured_reply: u32 = 0x668e33ef;

    pub const reserved_historic_request: u32 = 0x12560953;
    pub const reserved_historic_reply: u32 = 0x96744668;
    pub const reserved_nbd_server_log: u32 = 0x25609514;
    pub const extended_request: u32 = 0x21e41c71;
    pub const extended_reply: u32 = 0x6e8a278c;
};

pub const handshake_flags = struct {
    pub const fixed_newstyle: u16 = 1 << 0;
    pub const no_zeroes: u16 = 1 << 1;

    pub const supported: u16 = fixed_newstyle | no_zeroes;
};

pub const client_flags = struct {
    pub const fixed_newstyle: u32 = 1 << 0;
    pub const no_zeroes: u32 = 1 << 1;

    pub const base_supported: u32 = fixed_newstyle;

    pub fn supportedForHandshake(server_flags: u16) u32 {
        var flags: u32 = base_supported;
        if ((server_flags & handshake_flags.no_zeroes) != 0) {
            flags |= no_zeroes;
        }
        return flags;
    }
};

pub const transmission_flags = struct {
    pub const has_flags: u16 = 1 << 0;
    pub const read_only: u16 = 1 << 1;
    pub const send_flush: u16 = 1 << 2;
    pub const send_fua: u16 = 1 << 3;
    pub const rotational: u16 = 1 << 4;
    pub const send_trim: u16 = 1 << 5;
    pub const send_write_zeroes: u16 = 1 << 6;
    pub const send_df: u16 = 1 << 7;
    pub const can_multi_conn: u16 = 1 << 8;
    pub const send_resize: u16 = 1 << 9;
    pub const send_cache: u16 = 1 << 10;
    pub const send_fast_zero: u16 = 1 << 11;
    pub const block_status_payload: u16 = 1 << 12;

    pub const minimum: u16 = has_flags;
};

pub const command_flags = struct {
    pub const fua: u16 = 1 << 0;
    pub const no_hole: u16 = 1 << 1;
    pub const df: u16 = 1 << 2;
    pub const req_one: u16 = 1 << 3;
    pub const fast_zero: u16 = 1 << 4;
    pub const payload_len: u16 = 1 << 5;
};

pub const structured_reply_flags = struct {
    pub const done: u16 = 1 << 0;
};

pub const Option = enum(u32) {
    export_name = 1,
    abort = 2,
    list = 3,
    peek_export = 4,
    starttls = 5,
    info = 6,
    go = 7,
    structured_reply = 8,
    list_meta_context = 9,
    set_meta_context = 10,
    extended_headers = 11,
    _,
};

pub const OptionReply = enum(u32) {
    ack = 1,
    server = 2,
    info = 3,
    meta_context = 4,

    err_unsup = 0x80000001,
    err_policy = 0x80000002,
    err_invalid = 0x80000003,
    err_platform = 0x80000004,
    err_tls_reqd = 0x80000005,
    err_unknown = 0x80000006,
    err_shutdown = 0x80000007,
    err_block_size_reqd = 0x80000008,
    err_too_big = 0x80000009,
    err_ext_header_reqd = 0x8000000a,
    _,

    pub fn isError(self: OptionReply) bool {
        return (@intFromEnum(self) & 0x80000000) != 0;
    }
};

pub const Info = enum(u16) {
    export_ = 0,
    name = 1,
    description = 2,
    block_size = 3,
    _,
};

pub const Command = enum(u16) {
    read = 0,
    write = 1,
    disc = 2,
    flush = 3,
    trim = 4,
    cache = 5,
    write_zeroes = 6,
    block_status = 7,
    resize = 8,
    _,
};

pub const StructuredReplyType = enum(u16) {
    none = 0,
    offset_data = 1,
    offset_hole = 2,
    block_status = 5,
    block_status_ext = 6,

    error_ = 0x8001,
    error_offset = 0x8002,
    _,

    pub fn isError(self: StructuredReplyType) bool {
        return (@intFromEnum(self) & 0x8000) != 0;
    }
};

pub const ReplyError = enum(u32) {
    ok = 0,
    eperm = 1,
    eio = 5,
    enomem = 12,
    einval = 22,
    enospc = 28,
    eoverflow = 75,
    enotsup = 95,
    eshutdown = 108,
    _,
};

test "protocol magic values" {
    try std.testing.expectEqual(@as(u64, 0x4e42444d41474943), magic.init_passwd);
    try std.testing.expectEqual(@as(u64, 0x49484156454f5054), magic.opts);
    try std.testing.expectEqual(@as(u64, 0x0003e889045565a9), magic.option_reply);
    try std.testing.expectEqual(@as(u32, 0x25609513), magic.request);
    try std.testing.expectEqual(@as(u32, 0x67446698), magic.simple_reply);
    try std.testing.expectEqual(@as(u32, 0x668e33ef), magic.structured_reply);
}

test "flag bit values" {
    try std.testing.expectEqual(@as(u16, 0x0001), handshake_flags.fixed_newstyle);
    try std.testing.expectEqual(@as(u32, 0x00000002), client_flags.no_zeroes);
    try std.testing.expectEqual(@as(u16, 0x0001), transmission_flags.has_flags);
    try std.testing.expectEqual(@as(u16, 0x0020), command_flags.payload_len);
    try std.testing.expectEqual(@as(u16, 0x0001), structured_reply_flags.done);
}

test "reply type helpers identify error ranges" {
    try std.testing.expect(!OptionReply.ack.isError());
    try std.testing.expect(OptionReply.err_invalid.isError());
    try std.testing.expect(!StructuredReplyType.offset_data.isError());
    try std.testing.expect(StructuredReplyType.error_offset.isError());
}
