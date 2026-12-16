//! Just enough 2D physics for the chicks: dynamic circles in zero gravity,
//! kept inside an axis-aligned rectangle (the pen). Bodies bump each other with
//! restitution and friction, slow down by linear/angular damping, and the step
//! reports which circles touched. No static bodies, no other shapes, no joints.
//!
//! The solver follows Box2D's shape: contacts are found once per step,
//! including pairs not yet touching but close enough to meet this step
//! (speculative), velocities are solved with accumulated impulses, then
//! restitution is applied from the closing speed seen before solving, then
//! positions are integrated and leftover overlap pushed out.
//!
//! At most a hundred-odd bodies, so pairs are found brute force.
//! Pure Zig with no raylib dependency, so `zig build test` runs it natively.

const std = @import("std");
pub const Vec2 = @import("math.zig").Vec2;

fn vadd(a: Vec2, b: Vec2) Vec2 {
    return .{ .x = a.x + b.x, .y = a.y + b.y };
}
fn vsub(a: Vec2, b: Vec2) Vec2 {
    return .{ .x = a.x - b.x, .y = a.y - b.y };
}
fn scale(a: Vec2, k: f32) Vec2 {
    return .{ .x = a.x * k, .y = a.y * k };
}
fn dot(a: Vec2, b: Vec2) f32 {
    return a.x * b.x + a.y * b.y;
}

/// Closing speed (m/s) below which contacts don't bounce, so resting and
/// gently pushing bodies stay put instead of jittering (as in Box2D).
const restitution_threshold: f32 = 1;
/// Overlap (m) left alone by position correction, against jitter.
const slop: f32 = 0.005;
/// Fraction of the overlap removed per position iteration.
const baumgarte: f32 = 0.5;
const velocity_iterations = 8;
const position_iterations = 4;
/// Gap (m) within which pairs are solved before they touch. Covers the
/// fastest closing speed in the game (two chicks running at each other) per step.
const speculative: f32 = 0.25;
/// Extra gap (m) at which two circles still count as touching.
const touch_margin: f32 = 0.01;

pub const BodyOptions = struct {
    density: f32 = 1,
    friction: f32 = 0.6,
    restitution: f32 = 0,
    /// Velocity decay per second. There is no ground friction, so this is what
    /// stops bodies from sliding forever.
    linear_damping: f32 = 0,
    angular_damping: f32 = 0,
    lock_rotation: bool = false,
    /// Anything the caller wants back from `contacts`.
    tag: u32 = 0,
};

pub const Body = struct {
    pos: Vec2,
    vel: Vec2 = .{ .x = 0, .y = 0 },
    angle: f32 = 0,
    ang_vel: f32 = 0,
    radius: f32,
    mass: f32,
    inv_mass: f32,
    /// 0 when rotation is locked.
    inv_inertia: f32,
    friction: f32,
    restitution: f32,
    linear_damping: f32,
    angular_damping: f32,
    tag: u32,
    force: Vec2 = .{ .x = 0, .y = 0 },
    alive: bool = true,
};

pub const Handle = u16;
pub const Contact = [2]Handle;

/// A pair close enough to meet this step.
const Pair = struct {
    a: Handle,
    b: Handle,
    /// From a to b.
    n: Vec2,
    /// Surface distance at the start of the step; negative when overlapping.
    gap: f32,
    /// Normal speed before solving (negative when closing), for restitution.
    vn0: f32,
    /// Accumulated normal and friction impulses.
    jn: f32 = 0,
    jt: f32 = 0,
};

pub fn World(comptime capacity: usize) type {
    return struct {
        const Self = @This();
        /// Circles of similar size pack at most ~6 neighbours each.
        const max_pairs = capacity * 6;

        bodies: [capacity]Body = undefined,
        /// Slots in use are those below `len` with `alive` set.
        len: usize = 0,
        /// Inner half extents of the box bodies stay in, centered on the origin.
        bounds: Vec2,
        pairs: [max_pairs]Pair = undefined,
        n_pairs: usize = 0,
        contact_buf: [max_pairs]Contact = undefined,
        n_contacts: usize = 0,

        pub fn init(bounds: Vec2) Self {
            return .{ .bounds = bounds };
        }

        /// Adds a circle centered at `pos`. Asserts there's a free slot.
        pub fn add(self: *Self, pos: Vec2, radius: f32, opts: BodyOptions) Handle {
            const i = for (self.bodies[0..self.len], 0..) |b, i| {
                if (!b.alive) break i;
            } else blk: {
                std.debug.assert(self.len < capacity);
                self.len += 1;
                break :blk self.len - 1;
            };
            const mass = opts.density * std.math.pi * radius * radius;
            self.bodies[i] = .{
                .pos = pos,
                .radius = radius,
                .mass = mass,
                .inv_mass = 1 / mass,
                .inv_inertia = if (opts.lock_rotation) 0 else 1 / (0.5 * mass * radius * radius),
                .friction = opts.friction,
                .restitution = opts.restitution,
                .linear_damping = opts.linear_damping,
                .angular_damping = opts.angular_damping,
                .tag = opts.tag,
            };
            return @intCast(i);
        }

        pub fn remove(self: *Self, h: Handle) void {
            self.bodies[h].alive = false;
            while (self.len > 0 and !self.bodies[self.len - 1].alive) self.len -= 1;
        }

        pub fn get(self: *Self, h: Handle) *Body {
            std.debug.assert(self.bodies[h].alive);
            return &self.bodies[h];
        }

        pub fn at(self: *const Self, h: Handle) Body {
            std.debug.assert(self.bodies[h].alive);
            return self.bodies[h];
        }

        /// Force through the center for the next step only.
        pub fn applyForce(self: *Self, h: Handle, f: Vec2) void {
            const b = self.get(h);
            b.force = vadd(b.force, f);
        }

        /// Pairs of circles that met during the last step or touch after it.
        pub fn contacts(self: *const Self) []const Contact {
            return self.contact_buf[0..self.n_contacts];
        }

        pub fn step(self: *Self, dt: f32) void {
            const live = self.bodies[0..self.len];

            // Forces and damping (Box2D's implicit form, stable for any dt).
            for (live) |*b| {
                if (!b.alive) continue;
                b.vel = vadd(b.vel, scale(b.force, b.inv_mass * dt));
                b.vel = scale(b.vel, 1 / (1 + dt * b.linear_damping));
                b.ang_vel /= 1 + dt * b.angular_damping;
                b.force = .{ .x = 0, .y = 0 };
            }

            self.findPairs();
            // Velocities toward the walls before solving, for wall restitution.
            var pre: [capacity]Vec2 = undefined;
            for (live, 0..) |b, i| pre[i] = b.vel;

            for (0..velocity_iterations) |_| {
                for (self.pairs[0..self.n_pairs]) |*p| self.solveVelocity(p, dt);
                for (live) |*b| if (b.alive) self.stopAtWalls(b, dt);
            }
            for (self.pairs[0..self.n_pairs]) |*p| self.restitute(p);
            for (live, pre[0..live.len]) |*b, v0| if (b.alive) self.bounceWalls(b, v0, dt);

            for (live) |*b| {
                if (!b.alive) continue;
                b.pos = vadd(b.pos, scale(b.vel, dt));
                b.angle += b.ang_vel * dt;
            }

            // Leftover overlap; walls inside the loop, so a crowd pressed
            // against them still separates.
            for (0..position_iterations) |_| {
                for (self.pairs[0..self.n_pairs]) |p| self.solvePosition(p);
                for (live) |*b| if (b.alive) self.keepInside(b);
            }

            self.n_contacts = 0;
            for (self.pairs[0..self.n_pairs]) |p| {
                const a = self.bodies[p.a];
                const b = self.bodies[p.b];
                const d = vsub(b.pos, a.pos);
                const r = a.radius + b.radius + touch_margin;
                if (p.jn > 0 or dot(d, d) <= r * r) {
                    self.contact_buf[self.n_contacts] = .{ p.a, p.b };
                    self.n_contacts += 1;
                }
            }
        }

        fn findPairs(self: *Self) void {
            self.n_pairs = 0;
            const live = self.bodies[0..self.len];
            for (live, 0..) |*a, i| {
                if (!a.alive) continue;
                for (live[i + 1 ..], i + 1..) |*b, j| {
                    if (!b.alive) continue;
                    const d = vsub(b.pos, a.pos);
                    const r = a.radius + b.radius;
                    const reach = r + speculative;
                    const d2 = dot(d, d);
                    if (d2 >= reach * reach) continue;
                    if (self.n_pairs == max_pairs) return;
                    const dist = @sqrt(d2);
                    // Any direction if they sit exactly on each other.
                    const n: Vec2 = if (dist > 1e-6) scale(d, 1 / dist) else .{ .x = 1, .y = 0 };
                    self.pairs[self.n_pairs] = .{
                        .a = @intCast(i),
                        .b = @intCast(j),
                        .n = n,
                        .gap = dist - r,
                        .vn0 = dot(vsub(b.vel, a.vel), n),
                    };
                    self.n_pairs += 1;
                }
            }
        }

        /// Normal impulse so the pair closes at most its gap this step, and a
        /// Coulomb friction impulse that also spins bodies free to rotate.
        fn solveVelocity(self: *Self, p: *Pair, dt: f32) void {
            const a = &self.bodies[p.a];
            const b = &self.bodies[p.b];
            const n = p.n;
            const k = a.inv_mass + b.inv_mass;

            // Closing up to the gap is allowed; overlap is left to the
            // position pass, so no velocity is added to push apart.
            const allowed = -@max(p.gap, 0) / dt;
            const vn = dot(vsub(b.vel, a.vel), n);
            const jn = @max(p.jn + (allowed - vn) / k, 0);
            const dn = jn - p.jn;
            p.jn = jn;
            a.vel = vsub(a.vel, scale(n, dn * a.inv_mass));
            b.vel = vadd(b.vel, scale(n, dn * b.inv_mass));

            // Contact point velocities: a's surface at +n·ra, b's at -n·rb.
            const t: Vec2 = .{ .x = -n.y, .y = n.x };
            const va = vadd(a.vel, scale(t, a.ang_vel * a.radius));
            const vb = vsub(b.vel, scale(t, b.ang_vel * b.radius));
            const vt = dot(vsub(vb, va), t);
            const kt = k + a.radius * a.radius * a.inv_inertia + b.radius * b.radius * b.inv_inertia;
            const mu = @sqrt(a.friction * b.friction);
            const jt = std.math.clamp(p.jt - vt / kt, -mu * p.jn, mu * p.jn);
            const dt_ = jt - p.jt;
            p.jt = jt;
            a.vel = vsub(a.vel, scale(t, dt_ * a.inv_mass));
            b.vel = vadd(b.vel, scale(t, dt_ * b.inv_mass));
            a.ang_vel -= a.radius * dt_ * a.inv_inertia;
            b.ang_vel -= b.radius * dt_ * b.inv_inertia;
        }

        /// Pairs that collided this step and closed fast enough bounce apart.
        fn restitute(self: *Self, p: *Pair) void {
            if (p.jn == 0 or -p.vn0 <= restitution_threshold) return;
            const a = &self.bodies[p.a];
            const b = &self.bodies[p.b];
            const e = @max(a.restitution, b.restitution);
            const vn = dot(vsub(b.vel, a.vel), p.n);
            const target = -e * p.vn0;
            if (vn >= target) return;
            const j = (target - vn) / (a.inv_mass + b.inv_mass);
            p.jn += j;
            a.vel = vsub(a.vel, scale(p.n, j * a.inv_mass));
            b.vel = vadd(b.vel, scale(p.n, j * b.inv_mass));
        }

        /// Distance (m) a body can still move toward the wall on `side` of `axis`.
        fn wallGap(self: *const Self, b: *const Body, comptime axis: []const u8, side: f32) f32 {
            return @field(self.bounds, axis) - b.radius - side * @field(b.pos, axis);
        }

        fn stopAtWalls(self: *const Self, b: *Body, dt: f32) void {
            inline for (.{ "x", "y" }) |axis| {
                const v = &@field(b.vel, axis);
                const side: f32 = if (v.* >= 0) 1 else -1;
                const max_out = @max(self.wallGap(b, axis, side), 0) / dt;
                if (@abs(v.*) > max_out) v.* = side * max_out;
            }
        }

        /// A body that hit a wall this step faster than the threshold bounces.
        fn bounceWalls(self: *const Self, b: *Body, v0: Vec2, dt: f32) void {
            // Without restitution stopAtWalls already lands it on the wall.
            if (b.restitution == 0) return;
            inline for (.{ "x", "y" }) |axis| {
                const out = @field(v0, axis);
                const side: f32 = if (out >= 0) 1 else -1;
                if (@abs(out) > restitution_threshold and
                    self.wallGap(b, axis, side) - @abs(out) * dt <= 0)
                {
                    @field(b.vel, axis) = -out * b.restitution;
                }
            }
        }

        /// Pushes overlapping circles apart, the lighter one further.
        fn solvePosition(self: *Self, p: Pair) void {
            const a = &self.bodies[p.a];
            const b = &self.bodies[p.b];
            const d = vsub(b.pos, a.pos);
            const r = a.radius + b.radius;
            const d2 = dot(d, d);
            if (d2 >= r * r) return;
            const dist = @sqrt(d2);
            const n: Vec2 = if (dist > 1e-6) scale(d, 1 / dist) else p.n;
            const c = @max(0, r - dist - slop) * baumgarte / (a.inv_mass + b.inv_mass);
            a.pos = vsub(a.pos, scale(n, c * a.inv_mass));
            b.pos = vadd(b.pos, scale(n, c * b.inv_mass));
        }

        /// Clamps a body into the bounds.
        fn keepInside(self: *const Self, b: *Body) void {
            inline for (.{ "x", "y" }) |axis| {
                const lim = @max(0, @field(self.bounds, axis) - b.radius);
                @field(b.pos, axis) = std.math.clamp(@field(b.pos, axis), -lim, lim);
            }
        }
    };
}

// ---- tests -----------------------------------------------------------------

const testing = std.testing;
const big: Vec2 = .{ .x = 100, .y = 100 };

test "damped circle stops in zero gravity" {
    var w = World(4).init(big);
    const h = w.add(.{ .x = 0, .y = 0 }, 0.3, .{ .linear_damping = 4, .lock_rotation = true });
    w.get(h).vel = .{ .x = 5, .y = 0 };
    for (0..120) |_| w.step(1.0 / 60.0);
    const b = w.at(h);
    try testing.expect(@abs(b.vel.x) < 0.01);
    try testing.expect(b.pos.x > 0.5);
    try testing.expectApproxEqAbs(@as(f32, 0), b.pos.y, 1e-5);
}

test "bounds stop a circle at the wall" {
    var w = World(4).init(.{ .x = 2, .y = 2 });
    const h = w.add(.{ .x = 0, .y = 0 }, 0.3, .{});
    w.get(h).vel = .{ .x = 6, .y = 0 };
    for (0..60) |_| {
        w.step(1.0 / 60.0);
        try testing.expect(w.at(h).pos.x <= 2 - 0.3 + 1e-5);
    }
    try testing.expect(w.at(h).pos.x > 2 - 0.3 - 0.05);
}

test "restitution bounces off the wall only when fast" {
    var w = World(4).init(.{ .x = 1, .y = 1 });
    const fast = w.add(.{ .x = 0, .y = 0 }, 0.3, .{ .restitution = 0.5 });
    w.get(fast).vel = .{ .x = 6, .y = 0 };
    for (0..20) |_| w.step(1.0 / 60.0);
    try testing.expect(w.at(fast).vel.x < 0);
}

test "head-on circles separate and report a contact" {
    var w = World(4).init(big);
    const a = w.add(.{ .x = -1, .y = 0 }, 0.3, .{ .tag = 7 });
    const b = w.add(.{ .x = 1, .y = 0 }, 0.3, .{ .tag = 9 });
    w.get(a).vel = .{ .x = 3, .y = 0 };
    w.get(b).vel = .{ .x = -3, .y = 0 };
    var touched = false;
    for (0..60) |_| {
        w.step(1.0 / 60.0);
        for (w.contacts()) |c| {
            touched = touched or (w.at(c[0]).tag == 7 and w.at(c[1]).tag == 9);
        }
        const gap = w.at(b).pos.x - w.at(a).pos.x;
        try testing.expect(gap > 0.6 - 0.05);
    }
    try testing.expect(touched);
    // Equal masses, no restitution: both stop.
    try testing.expect(@abs(w.at(a).vel.x) < 0.01);
}

test "light body is pushed further than a heavy one" {
    var w = World(4).init(big);
    const heavy = w.add(.{ .x = 0, .y = 0 }, 0.3, .{ .density = 10 });
    const light = w.add(.{ .x = 0.4, .y = 0 }, 0.3, .{ .density = 0.1 });
    w.step(1.0 / 60.0);
    try testing.expect(@abs(w.at(heavy).pos.x) < 0.01);
    try testing.expect(w.at(light).pos.x > 0.5);
}

test "glancing hit spins a free body, not a locked one" {
    var w = World(4).init(big);
    const free = w.add(.{ .x = 0, .y = 0 }, 0.1, .{ .friction = 1 });
    const locked = w.add(.{ .x = 0, .y = 0.19 }, 0.1, .{ .friction = 1, .lock_rotation = true });
    w.get(locked).vel = .{ .x = 2, .y = -0.5 };
    w.step(1.0 / 60.0);
    try testing.expect(w.at(free).ang_vel != 0);
    try testing.expectEqual(@as(f32, 0), w.at(locked).ang_vel);
}

test "removed slots are reused" {
    var w = World(2).init(big);
    const a = w.add(.{ .x = 0, .y = 0 }, 0.3, .{});
    _ = w.add(.{ .x = 5, .y = 0 }, 0.3, .{});
    w.remove(a);
    const c = w.add(.{ .x = -5, .y = 0 }, 0.3, .{ .tag = 3 });
    try testing.expectEqual(a, c);
    try testing.expectEqual(@as(u32, 3), w.at(c).tag);
}

test "a crowd pushed into a corner stays inside, apart and finite" {
    // Like the game at its busiest: 48 chicks steered hard at one spot.
    const pen: Vec2 = .{ .x = 4, .y = 3 };
    var w = World(48).init(pen);
    var hs: [48]Handle = undefined;
    for (&hs, 0..) |*h, i| {
        const fi: f32 = @floatFromInt(i);
        h.* = w.add(.{ .x = -3 + @mod(fi, 8) * 0.8, .y = -2.5 + @floor(fi / 8) * 0.9 }, 0.3, .{
            .linear_damping = 3,
            .lock_rotation = true,
            .restitution = 0.2,
            .friction = 0.2,
        });
    }
    for (0..600) |_| {
        for (hs) |h| {
            const b = w.at(h);
            w.applyForce(h, scale(vsub(.{ .x = 4, .y = 3 }, b.pos), b.mass * 14));
        }
        w.step(1.0 / 60.0);
    }
    for (hs, 0..) |a, i| {
        const pa = w.at(a).pos;
        try testing.expect(std.math.isFinite(pa.x) and std.math.isFinite(pa.y));
        try testing.expect(@abs(pa.x) <= pen.x - 0.3 + 1e-4 and @abs(pa.y) <= pen.y - 0.3 + 1e-4);
        for (hs[i + 1 ..]) |b| {
            const d = vsub(w.at(b).pos, pa);
            // Some squeeze under a constant push is fine; no deep overlaps.
            try testing.expect(@sqrt(dot(d, d)) > 0.6 * 0.8);
        }
    }
}
