const std = @import("std");

const log = std.log.scoped(.raijin);

const FZF_EMPTY_RESULT = "";

var buffer: [4096]u8 = undefined;

pub const FindConfig = struct {
    follow: bool,
    hidden: bool,

    pub const default: @This() = .{ .follow = false, .hidden = false };
};

pub fn parse(args: []const [:0]const u8) FindConfig {
    var cfg: FindConfig = .default;
    for (args) |arg| {
        if (std.mem.eql(u8, arg, "--hidden")) cfg.hidden = true;
        if (std.mem.eql(u8, arg, "--follow")) cfg.follow = true;
    }
    return cfg;
}

fn create_argv(buf: [][:0]const u8, alloc: std.mem.Allocator, cfg: FindConfig) []const [:0]const u8 {
    var argv: std.ArrayList([:0]const u8) = .empty;
    defer argv.deinit(alloc);

    argv.append(alloc, "fzf") catch logOOM(@src());

    if (cfg.follow and cfg.hidden) {
        argv.append(alloc, "--walker=dir,hidden,follow") catch logOOM(@src());
    } else if (cfg.hidden)
        argv.append(alloc, "--walker=dir,hidden") catch logOOM(@src())
    else if (cfg.follow)
        argv.append(alloc, "--walker=dir,follow") catch logOOM(@src())
    else
        argv.append(alloc, "--walker=dir") catch logOOM(@src());

    @memcpy(buf[0..argv.items.len], argv.items);
    return buf[0..argv.items.len];
}

pub fn find(io: std.Io, alloc: std.mem.Allocator, cfg: FindConfig) [:0]const u8 {
    var buf: [128][:0]const u8 = undefined;
    const argv = create_argv(&buf, alloc, cfg);
    var fzf = std.process.spawn(io, .{
        .argv = argv,
        .stdout = .pipe,
    }) catch |err| {
        log.err("could not start fzf: {}", .{err});
        return FZF_EMPTY_RESULT;
    };
    defer fzf.kill(io);

    if (fzf.stdout) |stdout| {
        var stdout_buffer: [4096]u8 = undefined;
        var stdout_reader = stdout.reader(io, &stdout_buffer);
        var reader = &stdout_reader.interface;

        const res = reader.allocRemaining(alloc, .unlimited) catch std.process.fatal("Out of memory!", .{});
        defer alloc.free(res);

        const path = std.mem.trimEnd(u8, res, "\n");

        @memcpy(buffer[0..path.len], path);
        buffer[path.len] = 0;
        return buffer[0..path.len :0];
    }

    _ = fzf.wait(io) catch {};

    return FZF_EMPTY_RESULT;
}

pub fn goto(io: std.Io, shell: []const u8, path: [:0]const u8) void {
    if (path.len == 0) return;

    var child = std.process.spawn(io, .{
        .argv = &.{shell},
        .cwd = .{ .path = path },
        .stdin = .inherit,
        .stdout = .inherit,
        .stderr = .inherit,
    }) catch |err| {
        log.err("could not change dir to {s}: {}", .{ path, err });
        return;
    };
    defer child.kill(io);
    _ = child.wait(io) catch {};
}

fn logOOM(src: std.builtin.SourceLocation) noreturn {
    std.process.fatal("Out of memory, at {s}:{s}():{d}", .{ src.file, src.fn_name, src.line });
}
