const builtin = @import("builtin");
const std = @import("std");

const log = std.log.scoped(.raijin);

const raijin = @import("raijin");

const FZF_EMPTY_RESULT = "";

pub fn main(init: std.process.Init) !void {
    const is_debug = builtin.mode == .debug;
    var allocator = if (is_debug)
        std.heap.SafeAllocator.init(std.heap.page_allocator, .{})
    else
        std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer {
        if (is_debug) {
            const leaks = allocator.deinit();
            if (leaks > 0) std.debug.print("leaks: {d}", .{leaks});
        } else allocator.deinit();
    }

    const alloc = allocator.allocator();
    const io = init.io;

    const path = find(io, alloc) catch |err|
        std.process.fatal("could not find directories in cwd: {}", .{err});
    defer alloc.free(path);

    const shell = init.environ_map.get("SHELL") orelse "/bin/sh";
    change_dir(io, shell, path) catch |err|
        std.process.fatal("could not change directory to {s}: {}", .{ path, err });
}

fn find(io: std.Io, alloc: std.mem.Allocator) ![:0]const u8 {
    var fzf = std.process.spawn(io, .{
        .argv = &.{
            "fzf",
            "--layout=reverse",
            "--walker=dir,hidden,follow",
        },
        .stdout = .pipe,
    }) catch |err| {
        log.err("could not start fzf: {}", .{err});
        return error.FailToStart;
    };
    defer fzf.kill(io);

    if (fzf.stdout) |stdout| {
        var stdout_buffer: [4096]u8 = undefined;
        var stdout_reader = stdout.reader(io, &stdout_buffer);
        var reader = &stdout_reader.interface;

        const res = reader.allocRemaining(alloc, .unlimited) catch std.process.fatal("Out of memory!", .{});
        defer alloc.free(res);

        const path = std.mem.trimEnd(u8, res, "\n");

        return alloc.dupeSentinel(u8, path, 0) catch logOOM(@src());
    }

    _ = try fzf.wait(io);

    return FZF_EMPTY_RESULT;
}

fn change_dir(io: std.Io, shell: []const u8, path: [:0]const u8) !void {
    if (path.len == 0) return;

    var child = try std.process.spawn(io, .{
        .argv = &.{shell},
        .cwd = .{ .path = path },
        .stdin = .inherit,
        .stdout = .inherit,
        .stderr = .inherit,
    });
    defer child.kill(io);
    _ = try child.wait(io);
}

fn logOOM(src: std.builtin.SourceLocation) noreturn {
    std.process.fatal("Out of memory, at {s}:{s}():{d}", .{ src.file, src.fn_name, src.line });
}
