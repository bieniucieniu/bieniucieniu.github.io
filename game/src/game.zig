//! chicks: a pen of chicks seen from a low-res isometric camera, filling the
//! whole window. They wander at random and bump into each other. A click drops
//! a seed (a right click scatters a handful); every chick runs for the nearest
//! one and the first to touch it eats it, the rest retarget or go back to
//! wandering.
//!
//! Physics is a flat world of circles with zero gravity (physics.zig). The
//! floor (x, y) is drawn on the 3D ground plane (x, z) by engine.LowResView.
//! The pen is exactly the ground the view shows, so the window edges are its
//! walls (the world bounds).
//!
//! The canvas is transparent: the ground itself is the page's CSS background
//! (src/index.css), so it shows before the game has loaded.
//!
//! `kill` removes every chick and `respawn` brings a fresh flock (the site's
//! corner buttons, src/components/chicks-controls.tsx). Chicks hatch from an
//! egg when they appear and die in a puff of feathers when removed (curves in
//! math.anim).

const std = @import("std");
const engine = @import("engine.zig");
const rl = engine.rl;
const physics = engine.physics;
const Vec2 = physics.Vec2;
const to3 = engine.to3;
const anim = engine.math.anim;

fn vec2(x: f32, y: f32) Vec2 {
    return .{ .x = x, .y = y };
}

const min_chicks = 6;
const max_chicks = 48;
const max_seeds = 64;
const max_corpses = max_chicks * 2;
const max_particles = 256;

const chick_r: f32 = 0.3;
const seed_r: f32 = 0.08;

// Steering. Damping eats part of the target speed: steady state is
// v = steer_k / (steer_k + damping) * desired, so the desired speeds are set
// a bit above the speeds we want to see.
const chick_damping: f32 = 3;
const steer_k: f32 = 10;
const max_accel: f32 = 14;
const chase_speed: f32 = 3.4;
const wander_speed: f32 = 1.2;
const eat_time: f32 = 0.6;

const Chick = struct {
    body: physics.Handle,
    heading: f32,
    wander_dir: Vec2,
    wander_timer: f32,
    pause_timer: f32 = 0,
    eat_timer: f32 = 0,
    walk_phase: f32 = 0,
    wobble_phase: f32,
    tint: u8,
    /// Seconds since the hatch animation started; negative while waiting.
    hatch_t: f32,

    fn hatched(self: Chick) bool {
        return self.hatch_t >= anim.egg_end;
    }

    fn look(self: Chick, world: *const World) Look {
        return .{
            .pos = world.at(self.body).pos,
            .heading = self.heading,
            .tint = self.tint,
            .walk_phase = self.walk_phase,
            .eat_timer = self.eat_timer,
        };
    }
};

/// What drawing a chick needs; a dying chick keeps it after its body is gone.
const Look = struct {
    pos: Vec2,
    heading: f32,
    tint: u8,
    walk_phase: f32 = 0,
    eat_timer: f32 = 0,
};

/// A removed chick playing its death animation (no physics body).
const Corpse = struct {
    look: Look,
    /// Seconds since dying started; negative while waiting.
    t: f32,
};

/// Feathers and egg shell pieces: drawn boxes with simple ballistics.
const Particle = struct {
    pos: rl.Vector3,
    vel: rl.Vector3,
    size: f32,
    yaw: f32,
    spin: f32,
    gravity: f32,
    life: f32,
    max_life: f32,
    col: rl.Color,
};

const Seed = struct {
    body: physics.Handle = undefined,
    alive: bool = false,
};

const World = physics.World(max_chicks + max_seeds);

/// What a body is, stored in its tag: kind in the high bits, slot index in the
/// low ones.
const Tag = struct {
    const Kind = enum(u32) { chick = 1, seed = 2 };
    const shift = 16;

    fn make(kind: Kind, index: usize) u32 {
        return @backingInt(kind) << shift | @as(u32, @intCast(index));
    }

    fn of(tag: u32, kind: Kind) ?usize {
        if (tag >> shift != @backingInt(kind)) return null;
        return tag & ((1 << shift) - 1);
    }
};

// Greys only (r = g = b), kept dark so page text on top stays readable.
// engine.drawBox3 shades faces between 0.7× and ~1.05× of these.
const chick_grey: f32 = 118;
const head_lift = 10;
const beak = rl.grey(70);
const comb = rl.grey(140);
const eye = rl.black;
const seed_col = rl.grey(150);
const egg_col = rl.grey(165);
const shadow = rl.rgba(0, 0, 0, 60);

pub const Game = struct {
    world: World,
    view: engine.LowResView,
    step: engine.math.FixedStep = .{},
    /// Inner half extents of the pen, meters.
    pen: Vec2,
    chicks: [max_chicks]Chick = undefined,
    n_chicks: usize = 0,
    /// False after `kill`: the pen stays empty, also across resizes.
    populated: bool = true,
    seeds: [max_seeds]Seed = @splat(.{}),
    corpses: [max_corpses]Corpse = undefined,
    n_corpses: usize = 0,
    particles: [max_particles]Particle = undefined,
    n_particles: usize = 0,
    time: f32 = 0,
    rng: std.Random.DefaultPrng,

    pub fn init(self: *Game) void {
        const view: engine.LowResView = .init(rl.c.GetScreenWidth(), rl.c.GetScreenHeight(), .{});
        const pen = view.groundHalfExtents();
        self.* = .{
            .world = .init(pen),
            .view = view,
            .pen = pen,
            .rng = .init(0xc41c),
        };
        self.setChickCount(.{ 0, 0.8 });
    }

    fn rand(self: *Game) std.Random {
        return self.rng.random();
    }

    fn range(self: *Game, lo: f32, hi: f32) f32 {
        return lo + self.rand().float(f32) * (hi - lo);
    }

    fn randomDir(self: *Game) Vec2 {
        const a = self.range(0, std.math.tau);
        return vec2(@cos(a), @sin(a));
    }

    fn clampToPen(self: *const Game, p: Vec2, margin: f32) Vec2 {
        return vec2(
            std.math.clamp(p.x, -self.pen.x + margin, self.pen.x - margin),
            std.math.clamp(p.y, -self.pen.y + margin, self.pen.y - margin),
        );
    }

    /// Follows a window resize: new pen (the world bounds pull bodies back
    /// inside on the next step), chick count matched to the new area.
    fn resize(self: *Game) void {
        self.pen = self.view.groundHalfExtents();
        self.world.bounds = self.pen;
        self.setChickCount(.{ 0, 0.3 });
    }

    /// Matches the flock to the pen area (none when not `populated`). New
    /// chicks start hatching after a random delay in `delay` (seconds); removed
    /// ones die.
    fn setChickCount(self: *Game, delay: [2]f32) void {
        const want = if (self.populated)
            engine.math.chickCount(.{ .x = self.pen.x, .y = self.pen.y }, min_chicks, max_chicks)
        else
            0;
        while (self.n_chicks > want) self.removeLastChick();
        while (self.n_chicks < want) self.addChick(self.range(delay[0], delay[1]));
    }

    /// Removes the last chick's body; it keeps playing its death as a corpse.
    fn removeLastChick(self: *Game) void {
        self.n_chicks -= 1;
        const ch = self.chicks[self.n_chicks];
        // One still in its egg just vanishes.
        if (ch.hatched() and self.n_corpses < max_corpses) {
            self.corpses[self.n_corpses] = .{ .look = ch.look(&self.world), .t = -self.range(0, 0.25) };
            self.n_corpses += 1;
        }
        self.world.remove(ch.body);
    }

    /// Removes every chick. Seeds stay, and clicks still drop more.
    pub fn kill(self: *Game) void {
        self.populated = false;
        self.setChickCount(.{ 0, 0 });
    }

    /// Replaces the flock with a fresh one at new random spots; the new eggs
    /// appear once the old flock has started dying.
    pub fn respawn(self: *Game) void {
        self.kill();
        self.populated = true;
        self.setChickCount(.{ 0.35, 0.85 });
    }

    /// Adds a chick at a random spot that doesn't overlap the others. It hatches
    /// after `delay` seconds.
    fn addChick(self: *Game, delay: f32) void {
        const i = self.n_chicks;
        const m = chick_r * 2;
        var pos = vec2(0, 0);
        for (0..100) |_| {
            pos = vec2(self.range(-self.pen.x + m, self.pen.x - m), self.range(-self.pen.y + m, self.pen.y - m));
            const free = for (self.chicks[0..i]) |other| {
                const q = self.world.at(other.body).pos;
                const dx = q.x - pos.x;
                const dy = q.y - pos.y;
                if (dx * dx + dy * dy < 0.8 * 0.8) break false;
            } else true;
            if (free) break;
        }
        self.chicks[i] = .{
            .body = self.world.add(pos, chick_r, .{
                .linear_damping = chick_damping,
                .lock_rotation = true,
                .restitution = 0.2,
                .friction = 0.2,
                .tag = Tag.make(.chick, i),
            }),
            .heading = self.range(0, std.math.tau),
            .wander_dir = self.randomDir(),
            .wander_timer = self.range(0.2, 2),
            .wobble_phase = self.range(0, std.math.tau),
            .tint = @intFromFloat(chick_grey * self.range(0.85, 1.0)),
            .hatch_t = -delay,
        };
        self.n_chicks += 1;
    }

    fn spawnSeed(self: *Game, pos: Vec2) void {
        for (&self.seeds, 0..) |*s, i| {
            if (s.alive) continue;
            s.* = .{
                .body = self.world.add(self.clampToPen(pos, seed_r * 2), seed_r, .{
                    .density = 0.3,
                    .linear_damping = 6,
                    .angular_damping = 4,
                    .tag = Tag.make(.seed, i),
                }),
                .alive = true,
            };
            return;
        }
    }

    /// A click anywhere on the page, in window coordinates. `button` is the
    /// DOM MouseEvent.button: 2 (right) scatters seeds, anything else drops one.
    pub fn click(self: *Game, x: f32, y: f32, button: i32) void {
        const p = self.view.groundAt(x, y) orelse return;
        if (button != 2) return self.spawnSeed(p);
        for (0..8) |_| {
            const d = self.randomDir();
            const r = self.range(0.2, 1.4);
            self.spawnSeed(vec2(p.x + d.x * r, p.y + d.y * r));
        }
    }

    fn nearestSeed(self: *const Game, p: Vec2) ?Vec2 {
        var best: ?Vec2 = null;
        var best_d: f32 = std.math.inf(f32);
        for (self.seeds) |s| {
            if (!s.alive) continue;
            const q = self.world.at(s.body).pos;
            const d = (q.x - p.x) * (q.x - p.x) + (q.y - p.y) * (q.y - p.y);
            if (d < best_d) {
                best_d = d;
                best = q;
            }
        }
        return best;
    }

    /// Picks each chick's desired velocity and pushes it there with a force.
    fn steer(self: *Game, dt: f32) void {
        for (self.chicks[0..self.n_chicks]) |*ch| {
            const body = self.world.at(ch.body);
            const p = body.pos;
            const v = body.vel;
            var desired = vec2(0, 0);

            if (!ch.hatched()) {
                // Still in the egg: stay put.
            } else if (ch.eat_timer > 0) {
                ch.eat_timer -= dt;
            } else if (self.nearestSeed(p)) |target| {
                const dx = target.x - p.x;
                const dy = target.y - p.y;
                const len = @max(1e-4, @sqrt(dx * dx + dy * dy));
                const fwd = vec2(dx / len, dy / len);
                // Sideways wobble so the run isn't a laser-straight line; fades
                // out near the seed so they don't orbit it.
                const wob = @sin(self.time * 7 + ch.wobble_phase) * 0.35 * @min(1, len / 1.5);
                desired = vec2(
                    (fwd.x - fwd.y * wob) * chase_speed,
                    (fwd.y + fwd.x * wob) * chase_speed,
                );
                ch.pause_timer = 0;
            } else {
                ch.wander_timer -= dt;
                if (ch.wander_timer <= 0) {
                    ch.wander_timer = self.range(0.5, 2);
                    ch.wander_dir = self.randomDir();
                    if (self.rand().float(f32) < 0.3) ch.pause_timer = self.range(0.4, 1.5);
                }
                // Turn away from walls.
                if (@abs(p.x) > self.pen.x - 1 and std.math.sign(ch.wander_dir.x) == std.math.sign(p.x)) ch.wander_dir.x = -ch.wander_dir.x;
                if (@abs(p.y) > self.pen.y - 1 and std.math.sign(ch.wander_dir.y) == std.math.sign(p.y)) ch.wander_dir.y = -ch.wander_dir.y;

                if (ch.pause_timer > 0) {
                    ch.pause_timer -= dt;
                } else {
                    desired = vec2(ch.wander_dir.x * wander_speed, ch.wander_dir.y * wander_speed);
                }
            }

            const mass = body.mass;
            var ax = (desired.x - v.x) * steer_k;
            var ay = (desired.y - v.y) * steer_k;
            const a_len = @sqrt(ax * ax + ay * ay);
            if (a_len > max_accel) {
                ax *= max_accel / a_len;
                ay *= max_accel / a_len;
            }
            self.world.applyForce(ch.body, .{ .x = ax * mass, .y = ay * mass });

            // Face where we're going (drawing only; the body never rotates).
            const speed = @sqrt(v.x * v.x + v.y * v.y);
            if (speed > 0.15) {
                const want = std.math.atan2(v.y, v.x);
                var diff = want - ch.heading;
                diff = std.math.atan2(@sin(diff), @cos(diff));
                ch.heading += diff * @min(1, 10 * dt);
            }
            ch.walk_phase += speed * dt * 9;
        }
    }

    /// First chick to touch a seed eats it.
    fn eat(self: *Game) void {
        var dead: [max_seeds]bool = @splat(false);
        for (self.world.contacts()) |pair| {
            const a = self.world.at(pair[0]).tag;
            const b = self.world.at(pair[1]).tag;
            const ci = Tag.of(a, .chick) orelse Tag.of(b, .chick) orelse continue;
            const si = Tag.of(a, .seed) orelse Tag.of(b, .seed) orelse continue;
            if (!self.chicks[ci].hatched()) continue; // eggs don't eat
            if (dead[si]) continue; // someone else got it this step
            dead[si] = true;
            self.chicks[ci].eat_timer = eat_time;
        }
        for (&self.seeds, dead) |*s, d| {
            if (!d) continue;
            self.world.remove(s.body);
            s.alive = false;
        }
    }

    pub fn update(self: *Game, dt: f32) void {
        if (self.view.fit(rl.c.GetScreenWidth(), rl.c.GetScreenHeight())) self.resize();

        var n = self.step.steps(dt);
        while (n > 0) : (n -= 1) {
            self.time += self.step.dt;
            self.steer(self.step.dt);
            self.world.step(self.step.dt);
            self.eat();
            self.animate(self.step.dt);
        }
    }

    // ---- animation ----------------------------------------------------------

    /// Advances hatching, dying and particles; emits shells as an egg cracks
    /// and feathers as a chick starts dying.
    fn animate(self: *Game, dt: f32) void {
        for (self.chicks[0..self.n_chicks]) |*ch| {
            const before = ch.hatch_t;
            ch.hatch_t += dt;
            if (before < anim.egg_end and ch.hatch_t >= anim.egg_end) self.crackEgg(self.world.at(ch.body).pos);
        }

        var i: usize = 0;
        while (i < self.n_corpses) {
            const cp = &self.corpses[i];
            const before = cp.t;
            cp.t += dt;
            if (before <= 0 and cp.t > 0) self.puff(cp.look);
            if (cp.t >= anim.death_time) {
                self.n_corpses -= 1;
                self.corpses[i] = self.corpses[self.n_corpses];
            } else i += 1;
        }

        i = 0;
        while (i < self.n_particles) {
            const pt = &self.particles[i];
            pt.life -= dt;
            if (pt.life <= 0) {
                self.n_particles -= 1;
                self.particles[i] = self.particles[self.n_particles];
                continue;
            }
            pt.vel.y -= pt.gravity * dt;
            pt.pos = .{ .x = pt.pos.x + pt.vel.x * dt, .y = pt.pos.y + pt.vel.y * dt, .z = pt.pos.z + pt.vel.z * dt };
            if (pt.pos.y < pt.size / 2) {
                // Land and slide to a stop.
                pt.pos.y = pt.size / 2;
                pt.vel = .{ .x = pt.vel.x * 0.5, .y = 0, .z = pt.vel.z * 0.5 };
                pt.spin *= 0.5;
            }
            pt.yaw += pt.spin * dt;
            i += 1;
        }
    }

    fn emit(self: *Game, p: Particle) void {
        if (self.n_particles == max_particles) return;
        self.particles[self.n_particles] = p;
        self.n_particles += 1;
    }

    /// Two shell halves fly apart as the chick pops out.
    fn crackEgg(self: *Game, pos: Vec2) void {
        const d = self.randomDir();
        for ([_]f32{ 1, -1 }) |side| {
            self.emit(.{
                .pos = to3(pos, 0.3),
                .vel = .{ .x = d.x * side * 1.2, .y = 2.2, .z = d.y * side * 1.2 },
                .size = 0.16,
                .yaw = 0,
                .spin = side * 9,
                .gravity = 9.8,
                .life = 0.7,
                .max_life = 0.7,
                .col = egg_col,
            });
        }
    }

    /// A burst of feathers in the chick's colour.
    fn puff(self: *Game, look: Look) void {
        for (0..8) |_| {
            const d = self.randomDir();
            const speed = self.range(0.6, 1.8);
            self.emit(.{
                .pos = to3(look.pos, self.range(0.2, 0.5)),
                .vel = .{ .x = d.x * speed, .y = self.range(1.2, 2.6), .z = d.y * speed },
                .size = self.range(0.05, 0.09),
                .yaw = self.range(0, std.math.tau),
                .spin = self.range(-12, 12),
                .gravity = 3.5,
                .life = self.range(0.6, 1.0),
                .max_life = 1.0,
                .col = rl.grey(look.tint + head_lift),
            });
        }
    }

    // ---- drawing ------------------------------------------------------------

    fn box(center: rl.Vector3, l: f32, h: f32, w: f32, yaw: f32, col: rl.Color) void {
        engine.drawBox3(center, .{ .x = l, .y = h, .z = w }, yaw, col);
    }

    /// Draws a chick `scale`d around its feet, raised by `lift` and turned an
    /// extra `spin` (the hatch and death animations use these).
    fn drawChick(look: Look, scale: f32, lift: f32, spin: f32) void {
        if (scale <= 0) return;
        const p = look.pos;
        const h = look.heading + spin;
        const f = vec2(@cos(h), @sin(h)); // forward
        const sd = vec2(-f.y, f.x); // side
        const Rig = struct {
            p: Vec2,
            f: Vec2,
            sd: Vec2,
            k: f32,
            lift: f32,
            yaw: f32,

            fn part(r: @This(), along: f32, side: f32, height: f32, l: f32, hh: f32, w: f32, col: rl.Color) void {
                const a = along * r.k;
                const s = side * r.k;
                box(
                    to3(vec2(r.p.x + r.f.x * a + r.sd.x * s, r.p.y + r.f.y * a + r.sd.y * s), height * r.k + r.lift),
                    l * r.k,
                    hh * r.k,
                    w * r.k,
                    r.yaw,
                    col,
                );
            }
        };
        const rig: Rig = .{ .p = p, .f = f, .sd = sd, .k = scale, .lift = lift, .yaw = h };

        const bob = 0.05 * @abs(@sin(look.walk_phase));
        const eating = look.eat_timer > 0;
        // While eating the head dips to the ground a few times.
        const peck = if (eating) @abs(@sin((eat_time - look.eat_timer) * 16)) else 0;
        const head_fwd: f32 = if (eating) 0.3 else 0.2;
        const head_h: f32 = if (eating) 0.22 + 0.15 * peck else 0.56 + bob;
        const body_col = rl.grey(look.tint);
        const head_col = rl.grey(look.tint + head_lift);

        engine.drawDisc3(to3(p, 0.005), chick_r * 0.95 * @min(scale, 1), shadow);
        // Legs.
        rig.part(0, 0.09, 0.07, 0.05, 0.14, 0.05, beak);
        rig.part(0, -0.09, 0.07, 0.05, 0.14, 0.05, beak);
        // Body and tail.
        rig.part(0, 0, 0.3 + bob, 0.46, 0.34, 0.4, body_col);
        rig.part(-0.28, 0, 0.42 + bob, 0.12, 0.16, 0.2, body_col);
        // Head, beak, comb, eyes.
        rig.part(head_fwd, 0, head_h, 0.28, 0.26, 0.26, head_col);
        rig.part(head_fwd + 0.18, 0, head_h - 0.03, 0.12, 0.07, 0.1, beak);
        rig.part(head_fwd - 0.02, 0, head_h + 0.16, 0.14, 0.07, 0.05, comb);
        rig.part(head_fwd + 0.08, 0.13, head_h + 0.04, 0.06, 0.06, 0.02, eye);
        rig.part(head_fwd + 0.08, -0.13, head_h + 0.04, 0.06, 0.06, 0.02, eye);
    }

    /// An egg: two stacked boxes, so it reads rounder than one.
    fn drawEgg(pos: Vec2, scale: f32, wobble: f32) void {
        if (scale <= 0) return;
        engine.drawDisc3(to3(pos, 0.005), 0.18 * @min(scale, 1), shadow);
        box(to3(pos, 0.14 * scale), 0.3 * scale, 0.28 * scale, 0.3 * scale, wobble, egg_col);
        box(to3(pos, 0.34 * scale), 0.2 * scale, 0.14 * scale, 0.2 * scale, wobble, egg_col);
    }

    fn drawParticle(pt: Particle) void {
        // Shrink away over the last third of the life.
        const k = @min(1, pt.life / (pt.max_life / 3));
        const s = pt.size * k;
        box(pt.pos, s, s, s, pt.yaw, pt.col);
    }

    fn drawSeed(self: *const Game, s: Seed) void {
        const ps = self.world.at(s.body);
        engine.drawDisc3(to3(ps.pos, 0.005), seed_r * 1.1, shadow);
        box(to3(ps.pos, seed_r), seed_r * 2, seed_r * 1.6, seed_r * 1.4, ps.angle, seed_col);
    }

    pub fn draw(self: *Game) void {
        self.view.begin(rl.blank);
        for (self.seeds) |s| if (s.alive) self.drawSeed(s);
        for (self.chicks[0..self.n_chicks]) |ch| {
            if (ch.hatched()) {
                drawChick(ch.look(&self.world), anim.hatchScale(ch.hatch_t), 0, 0);
            } else {
                drawEgg(self.world.at(ch.body).pos, anim.eggScale(ch.hatch_t), anim.eggWobble(ch.hatch_t));
            }
        }
        for (self.corpses[0..self.n_corpses]) |cp| {
            const d = anim.death(cp.t);
            drawChick(cp.look, d.scale, d.lift, d.spin);
        }
        for (self.particles[0..self.n_particles]) |pt| drawParticle(pt);
        self.view.end();

        rl.c.ClearBackground(rl.blank);
        self.view.present();
    }
};
