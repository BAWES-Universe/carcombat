//! In metres and seconds, matching FurnaceBay's planes and HeatBall's
//! radius, speed cap and low bumper loft. Pure so trajectories can be
//! checked without a database or a client physics process.
use crate::rules::{self, Vec3, dot, len, sub};

pub const R: f32 = 2.15;
const WIDTH: f32 = 38.;
const END: f32 = 59.;
const POST: f32 = 14.;
const BAR: f32 = 11.;
const ROOF: f32 = 30.;
const CUT: f32 = 12.;
const LIMIT: f32 = 54.;

pub struct Car {
    pub id: u64,
    pub team: u8,
    pub p: Vec3,
    pub v: Vec3,
    pub nose: Vec3,
}

pub struct Ball {
    pub p: Vec3,
    pub v: Vec3,
}

fn advance(a: Vec3, b: Vec3, dt: f32) -> Vec3 {
    [a[0] + b[0] * dt, a[1] + b[1] * dt, a[2] + b[2] * dt]
}

/// A claimed velocity alone must not let a stationary car punt the ball.
/// Keep ordinary jitter tolerance, but require motion in the claimed direction.
/// A clamped move can correct the body without contributing shot power.
pub fn contact_motion(verdict: rules::MoveVerdict, previous: Vec3, dt: f32) -> rules::MoveVerdict {
    use rules::MoveVerdict::*;
    match verdict {
        Accept { pos, vel } => {
            let unit = rules::norm_dir(vel).unwrap_or([0.; 3]);
            let measured = dot(sub(pos, previous), unit) / dt;
            let speed = len(vel).min(measured.max(0.) * 1.4);
            Accept {
                pos,
                vel: advance([0.; 3], unit, speed),
            }
        }
        Clamp { pos, .. } => Clamp { pos, vel: [0.; 3] },
        Reject => Reject,
    }
}

fn bound(p: &mut f32, v: &mut f32, top: f32) {
    if p.abs() > top {
        *p = top.copysign(*p);
        if *v * *p > 0. {
            *v *= -0.71;
        }
    }
}

impl Ball {
    /// Contact with the swept bumper capsule. Cars are 20 Hz sampled
    /// bodies. Rewind along each car's accepted track within the tick.
    pub fn strike(&mut self, c: &Car, rewind: f32) -> bool {
        let center = advance(c.p, c.v, -rewind);
        let point = advance(
            center,
            c.nose,
            dot(sub(self.p, center), c.nose).clamp(-1.3, 1.3),
        );
        let d = sub(self.p, point);
        let gap = len(d);
        if gap > R + 1.05 {
            return false;
        }
        let n = rules::norm_dir(d).unwrap_or(c.nose);
        let closing = dot(sub(c.v, self.v), n);
        if closing <= 0. {
            return false;
        }
        self.p = advance(self.p, n, R + 1.05 - gap);
        self.v = advance(self.v, n, 1.52 * closing);
        if center[1] < 1.6 && self.p[1] < R + 0.75 {
            self.v[1] = self.v[1].min(4. + len(self.v) * 0.16);
        }
        let s = len(self.v);
        if s > LIMIT {
            self.v = advance([0.; 3], self.v, LIMIT / s);
        }
        closing > 0.8
    }

    /// Return the scoring team only when the whole ball is across the
    /// goal line. Corner banks reflect in the actual 45 degree plane.
    pub fn step(&mut self, dt: f32) -> u8 {
        self.v[1] -= 18.13 * dt;
        self.v = advance(self.v, self.v, -0.24 * dt);
        self.p = advance(self.p, self.v, dt);
        let [x, y, z] = &mut self.p;
        let [vx, vy, vz] = &mut self.v;
        if *y < R {
            *y = R;
            *vy = if *vy < -1.1 { -*vy * 0.71 } else { 0. };
        }
        bound(y, vy, ROOF - R);
        bound(x, vx, WIDTH - R);
        let corner = x.abs() + z.abs() - (WIDTH + END - CUT - R * std::f32::consts::SQRT_2);
        if corner > 0. {
            let (a, b) = (x.signum(), z.signum());
            *x -= corner * a * 0.5;
            *z -= corner * b * 0.5;
            let impulse = (*vx * a + *vz * b).max(0.) * 0.855;
            *vx -= impulse * a;
            *vz -= impulse * b;
        }
        if x.abs() <= POST - R && *y <= BAR - R {
            if z.abs() >= END + R {
                return if *z > 0. { 2 } else { 1 };
            }
        } else {
            bound(z, vz, END - R);
        }
        0
    }
}

/// The best placed car presses. Its partner covers between ball and
/// home, opening a lane for a rebound instead of mirroring the striker.
pub fn steer(me: &Car, field: &[Car], ball: &Ball, dt: f32, skill: u8) -> (Vec3, Vec3, f32) {
    let side = if me.team == 1 { 1. } else { -1. };
    let [x, _, z] = me.p;
    let cost = |c: &Car| {
        let distance = rules::dist_xz(c.p, ball.p);
        distance
            + if (ball.p[2] - c.p[2]) * side > 2. {
                12.
            } else {
                0.
            }
    };
    let attack = field
        .iter()
        .all(|c| c.team != me.team || cost(c) >= cost(me))
        || ball.p[2] * side > 42.;
    let d = rules::dist_xz(me.p, ball.p);
    let predict = ((d - 4.) / 40.).clamp(0., 0.55) * (0.65 + skill as f32 * 0.15);
    let mut aim = advance(ball.p, ball.v, predict);
    if attack {
        let offset = ((d - 6.) * 0.57).clamp(0., 9.);
        let line = rules::norm_dir([aim[0], 0., aim[2] + side * END]).unwrap_or([0., 0., side]);
        aim = advance(aim, line, offset);
        if (aim[2] - z) * side > 4. && d > 8. {
            aim[0] += 8f32.copysign(x - aim[0]);
        }
    } else {
        aim = [aim[0] * 0.53, 0., side * END * 0.61 + aim[2] * 0.39];
    }
    let dx = aim[0].clamp(-34., 34.) - x;
    let dz = aim[2].clamp(-56., 56.) - z;
    let mut yaw = (-me.nose[0]).atan2(-me.nose[2]);
    let error = (-dx).atan2(-dz) - yaw;
    let turn = error.sin().atan2(error.cos());
    let rate = dt * (2.45 + skill as f32 * 0.37);
    yaw += turn.clamp(-rate, rate);
    let mut speed = len(me.v);
    let cruise = if attack {
        28. + skill as f32 * 5.5
    } else {
        (dx.hypot(dz) - 3.).clamp(0., 24.)
    };
    let target = cruise * turn.cos().clamp(0.1, 1.);
    speed += (target - speed).clamp(-dt * 29., dt * (14. + skill as f32 * 1.5));
    let mut p = advance(me.p, [-yaw.sin(), 0., -yaw.cos()], dt * speed);
    p[0] = p[0].clamp(-35.7, 35.7);
    p[2] = p[2].clamp(-56.7, 56.7);
    let over = (p[0].abs() + p[2].abs() - (WIDTH + END - CUT - 3.)).max(0.);
    p[0] -= over * 0.5 * p[0].signum();
    p[2] -= over * 0.5 * p[2].signum();
    let v = advance([0.; 3], sub(p, me.p), 1. / dt);
    (p, v, yaw)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn stationary_reports_cannot_launch_the_ball() {
        use rules::MoveVerdict::Accept;
        let pos = [0.; 3];
        let vel = [0., 0., -45.];
        let shot = Accept { pos, vel };
        assert_eq!(
            contact_motion(shot, pos, 0.05),
            Accept { pos, vel: [0.; 3] }
        );
        assert_eq!(
            contact_motion(shot, [0., 0., -2.], 0.05),
            Accept { pos, vel: [0.; 3] }
        );
        assert_eq!(contact_motion(shot, [0., 0., 2.], 0.05), shot);
    }

    #[test]
    fn whole_ball_under_bar_inside_posts() {
        let score = |x, y, z| {
            Ball {
                p: [x, y, z],
                v: [0.; 3],
            }
            .step(0.)
        };
        assert_eq!(score(0., R, -61.14), 0);
        assert_eq!(score(0., R, -61.16), 1);
        assert_eq!(score(0., R, 61.16), 2);
        assert_eq!(score(12., R, 61.16), 0);
        assert_eq!(score(0., 9., 61.16), 0);
    }

    #[test]
    fn hit_bank_and_speed_cap() {
        let mut ball = Ball {
            p: [0., R, 0.],
            v: [0.; 3],
        };
        let car = Car {
            id: 1,
            team: 1,
            p: [0., 1., 3.9],
            v: [0., 0., -63.],
            nose: [0., 0., -1.],
        };
        assert!(ball.strike(&car, 0.));
        assert!(ball.v[2] < -40. && len(ball.v) <= 54.01);
        assert!(ball.v[1] < 20.);
        let mut corner = Ball {
            p: [32., R, 51.],
            v: [20., 0., 20.],
        };
        assert_eq!(corner.step(0.01), 0);
        assert!(corner.v[0] < 0. && corner.v[2] < 0.);
    }
}
