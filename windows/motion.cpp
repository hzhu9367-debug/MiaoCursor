#include "motion.h"

namespace {
constexpr double circle = 6.28318530717958647693;

Action pawFor(int mask) {
    if ((mask & 4) || mask == 3) return Action::middle;
    return mask == 2 ? Action::right : Action::left;
}

// Periodic cubic Hermite interpolation shared by paws, hips and spine.
// Stance segments keep a constant horizontal speed. Height tangents are
// level at zero so a toe never travels below the support plane.
struct Cycle {
    int i;
    double t;

    explicit Cycle(double turns) {
        const double x = (turns - std::floor(turns)) * 12;
        i = static_cast<int>(x) % 12;
        t = x - std::floor(x);
    }

    double sample(const double (&v)[12], bool floor = false, int stance = -1) const {
        const int j = (i+1)%12;
        const double a = v[(i+11)%12], b = v[i], c = v[j], d = v[(i+2)%12];
        double m = floor && b == 0 ? 0 : (c-a)*0.5;
        double n = floor && c == 0 ? 0 : (d-b)*0.5;
        if (stance >= 0) {
            if (i >= stance && i <= stance+3) m = -10;
            if (j >= stance && j <= stance+3) n = -10;
        }
        return b + t * (m + t * (3*(c-b)-2*m-n + t*(2*(b-c)+m+n)));
    }
};
} // namespace

std::optional<Action> CatMotion::ShakeDetector::observe(Point previous, Point point, double now) {
    if (!anchor) anchor = previous;
    const double dx = point.x - anchor->x, dy = point.y - anchor->y;
    const double length = std::hypot(dx, dy);
    if (length < 16) return {};
    anchor = point;
    const Point next{dx/length, dy/length};
    const bool reversed = heading.x*next.x + heading.y*next.y < -0.76;
    const bool quick = now-headingTime <= 0.16;
    heading = next;
    headingTime = now;
    if (!quick || now-lastTurn > 0.26) turns = 0;
    if (!quick || !reversed) return {};
    lastTurn = now;
    ++turns;
    if (turns >= 4) return Action::dizzy;
    if (turns >= 2) return Action::shake;
    return {};
}

void CatMotion::reset() { *this = CatMotion{}; }

void CatMotion::volumeChanged(double now) {
    lastActivity = now;
    feedback = Feedback{Action::volume, now + 0.85};
    shake = ShakeDetector{};
}

Action CatMotion::update(double now, Point position, int buttons, bool scrolling) {
    const int mask = buttons & 7;
    if (!lastPosition) {
        lastPosition = position;
        lastActivity = now;
    }
    const Point previous = *lastPosition;
    const double distance = std::hypot(position.x-previous.x,position.y-previous.y);
    const bool moved = distance > 1.25, jumped = distance > 300;
    if (moved) {
        lastPosition = position;
        lastActivity = now;
        movingUntil = jumped ? now : now + 0.115;
    }
    if (mask != held) {
        lastActivity = now;
        dragging = false;
        held = mask;
        pressOrigin = position;
        if (mask) feedback = Feedback{pawFor(mask), now + 0.22};
    }
    if (jumped) {
        pressOrigin = position;
        if (feedback && (feedback->action == Action::shake || feedback->action == Action::dizzy))
            feedback.reset();
    }
    if (mask || scrolling || jumped) shake = ShakeDetector{};
    if (mask) {
        lastActivity = now;
        if (mask == 1 && std::hypot(position.x-pressOrigin.x,position.y-pressOrigin.y) >= 5) {
            dragging = true;
            feedback.reset();
        }
        return dragging ? Action::drag : pawFor(mask);
    }
    if (scrolling) {
        lastActivity = now;
        feedback = Feedback{Action::scroll, now + 0.32};
    } else if (moved && !jumped) {
        if (const auto reaction = shake.observe(previous, position, now))
            feedback = Feedback{*reaction, now + (*reaction == Action::dizzy ? 1.15 : 0.52)};
    }
    if (feedback && feedback->until > now) return feedback->action;
    if (now < movingUntil) return Action::move;
    return now-lastActivity >= 7 ? Action::sleep : Action::idle;
}

// Closed-form critically damped joint response. Preserving velocity at
// reversals also makes an interrupted transition smooth.
double CatRig::Joint::follow(double target, double rate, double dt, bool angle) {
    const double diff = angle ? -angleDelta(value,target) : value-target;
    const double q = speed + rate*diff;
    const double decay = std::exp(-rate*dt);
    value += (diff + q*dt)*decay - diff;
    speed = (speed - q*rate*dt)*decay;
    return value;
}

void CatRig::WeightTransfer::coast(double dt) {
    const double decay = std::exp(-13*dt), c = std::cos(23*dt), s = std::sin(23*dt);
    const double b = (velocity + 13*displacement)/23;
    const double next = decay*(displacement*c + b*s);
    velocity = 23*decay*(b*c - displacement*s) - 13*next;
    displacement = next;
}

double CatRig::WeightTransfer::update(double speed, double dt) {
    if (dt > 0) {
        const double next = smooth(35,1050,speed);
        coast(dt*0.5);
        velocity += 60*(next-effort);
        effort = next;
        coast(dt*0.5);
    }
    return std::tanh(displacement);
}

CatPose CatRig::sample(Action a, double now, Point velocity, double scroll) {
    const double wall = std::max(0.,now-last.value_or(now));
    const double dt = std::min(a == previous && (a == Action::idle || a == Action::sleep) ? 0.14 : 0.042, wall);
    last = now;
    if (previous != a) {
        changedAt = now;
        if (previous == Action::scroll)
            rollGoal = std::round((rollGoal + scrollSign*0.82)/circle)*circle;
        previous = a;
    }
    pose.time += dt;
    const double t = pose.time;
    if (t > blinkAt + 0.20) {
        constexpr double blinks[] = {3.9,2.92,0.34,4.8,3.11};
        blinkAt += blinks[++blinkNumber % 5];
    }
    pose.blink = smooth(0,0.062,t-blinkAt) * (1-smooth(0.074,0.181,t-blinkAt));
    const double alpha = 1-std::exp(-dt*28);
    vx += (std::clamp(velocity.x,-2200.,2200.)-vx)*alpha;
    vy += (std::clamp(velocity.y,-2200.,2200.)-vy)*alpha;
    const double speed = std::hypot(vx,vy);
    const bool moving = a == Action::move || a == Action::drag;
    if (moving && speed > 12) {
        const double dir = std::atan2(vx,vy);
        if (now-lastMotion > 0.45) {
            direction = dir;
            // Start short swipes with a hind push, only if all paws have settled.
            if (pose.step < 0.0005)
                pose.gait = (std::ceil(pose.gait/circle-0.66)+0.66)*circle;
        } else {
            direction += angleDelta(direction,dir)*(1-std::exp(-dt*std::min(48.,10+speed/10)));
        }
        if (std::abs(std::sin(direction)) > 0.28) restingSide = std::sin(direction) < 0 ? -1 : 1;
        lastMotion = now;
    }
    const double stride = moving ? (0.20+0.8*smooth(0,265,speed))*smooth(1,22,speed) : 0;
    const double fast = smooth(355,1040,speed);
    pose.step = walk.follow(stride,stride > pose.step ? 31 : 22,dt);
    pose.sprint = run.follow(moving ? fast : 0,fast > pose.sprint ? 25 : 19,dt);
    const double rhythm = (5 + 8.7*smooth(5,400,speed) + 5.1*pose.sprint)*smooth(0,0.2,pose.step);
    pose.gait += (cadence + rhythm)*0.5*dt;
    cadence = rhythm;
    pose.tailPhase += dt*(2.4 + 2.5*pose.step);
    const bool pressing = a == Action::left || a == Action::right || a == Action::middle;
    // Forget the old running direction on a paw tap, just as on Mac.
    if (pressing) lastMotion = -std::numeric_limits<double>::infinity();
    const double relax = moving || a == Action::idle ? smooth(0.17,0.60,now-lastMotion) : 1;
    const double restYaw = restingSide*(pressing ? 0.72 : 1.1);
    const double desiredBody = direction + angleDelta(direction,restYaw)*relax;
    const double desiredHead = direction + angleDelta(direction,restingSide*0.12)*relax;
    pose.body = torso.follow(desiredBody,moving ? 18 : 15,dt,true);
    pose.face = head.follow(desiredHead,moving ? 34 : 27,dt,true);
    pose.tail = tail.follow(pose.body,14,dt,true);
    // The tuft follows the turn last and rises more slowly after braking.
    pose.tipYaw = tip.follow(pose.tail,18,dt,true);
    const double extensionGoal = std::max(a == Action::drag ? 0.76 : 0,pose.step*(0.18+0.82*pose.sprint));
    pose.stream = stream.follow(extensionGoal,extensionGoal > pose.stream ? 21 : 11,dt);
    const double turn = std::clamp(angleDelta(pose.body,pose.face),-1.,1.);
    pose.bank = bank.follow(turn*pose.step,25,dt);
    pose.pitch = load.update(moving ? speed : 0,dt);
    const double look = 1-std::exp(-dt*32);
    pose.look.x += (std::tanh(vx/260)-pose.look.x)*look;
    pose.look.y += (std::tanh(vy/360)-pose.look.y)*look;
    pose.left = left.follow(a == Action::left || a == Action::middle,pressing ? 46 : 27,dt);
    pose.right = right.follow(a == Action::right || a == Action::middle,pressing ? 46 : 27,dt);
    pose.drag = drag.follow(a == Action::drag,26,dt);
    pose.sleep = sleep.follow(a == Action::sleep,a == Action::sleep ? 8 : 21,dt);
    pose.sit = sit.follow(a == Action::load,14,dt);
    pose.meow = meow.follow(a == Action::volume,26,dt);
    pose.dizzy = dizzy.follow(a == Action::dizzy,15,dt);
    pose.shake = shake.follow(a == Action::shake,30,dt);
    if (a == Action::scroll) {
        if (scroll != 0) scrollSign = scroll < 0 ? -1 : 1;
        rollGoal += std::clamp(scroll,-0.55,0.55) + scrollSign*dt*3.8;
    }
    pose.roll = spin.follow(rollGoal,a == Action::scroll ? 23 : 16,dt);
    const bool rolling = a == Action::scroll || std::abs(rollGoal-pose.roll) > 0.14;
    pose.curl = curl.follow(rolling,rolling ? 26 : 16,dt);
    pose.settled = (a == Action::sleep && now-changedAt > 1.0) ||
        (a == Action::idle && now-changedAt > 0.70 && now-lastMotion > 0.88 &&
         pose.curl < 0.008 && std::abs(angleDelta(pose.body,restYaw)) < 0.05);
    return pose;
}

Stride::Stride(const CatPose& p) {
    turns = p.gait / circle;
    const double active = (1-p.sleep)*(1-p.curl)*(1-p.sit);
    step = p.step*active;
    gallop = step*p.sprint;
    const double walk = step-gallop;
    const Cycle cycle(turns);
    const double bounce = (1-std::cos(p.gait*2))*walk;
    const double weight = p.pitch*active;
    compression = weight*weight;
    shift = -1.9*weight;

    // Long flight, forefoot load, gathered suspension, hind compression.
    const double front = cycle.sample({-6,-4,0,3.4,3,0.2,-2.8,-3,-4,-5.5,-7.5,-8});
    const double back = cycle.sample({-7,-7.8,-7.5,-6,-4.6,-3.5,-2,-0.2,2.3,2.7,0,-4});
    shoulder = front*gallop - 1.45*bounce - 2.9*weight + 2.5*compression;
    hip = back*gallop - 1.25*bounce + 3.4*weight + 2.5*compression;
    center = (shoulder+hip)*0.5;
    stretch = cycle.sample({4.1,3.8,2.6,0.9,-1,-3.1,-4.3,-4,-2.8,-0.7,1.6,3.3})*gallop - 1.9*compression;
    arch = cycle.sample({0,0.1,0.5,1.4,2.7,4.1,4.6,4,2.5,1.1,0.3,0})*gallop + compression;
    head = cycle.sample({-3.8,-2.4,-0.4,1.7,2.8,2.1,0.5,-0.8,-1.5,-2.5,-3.6,-4.4})*gallop
        - 0.96*bounce - 2.5*weight + 1.6*compression;
    nod = 0.009*(front-back)*gallop - 0.066*weight;
    ear = cycle.sample({-1,-1.4,-0.3,1.3,2.1,1,0,-0.6,-0.4,0,0.2,-0.2})*gallop - weight;
    tailBase = (back-front)*0.45*gallop + 1.8*weight;
    tailTip = cycle.sample({1,4,5.1,3.7,0,-3,-4.4,-3.3,-1.1,-1.3,-2.3,-1.6})*gallop - 3.5*weight;
    airborne = cycle.sample({1,0.54,0,0,0,0,0.38,0,0,0,0,0.55},true)*gallop;
}

Paw Stride::paw(bool fore, double side) const {
    const double sign = fore ? 1 : -1;
    const double origin = 16*sign;
    const double phase = (turns - (fore ? 0.04 : 0.46) + (side < 0 ? 0.5 : 0))*circle;
    const double swing = std::max(0.,-std::sin(phase));
    const double walk = step-gallop;
    const Cycle tick(turns + side*(fore ? 0.036 : -0.033));
    double reach, height;
    if (fore) {
        reach = tick.sample({37,37,31,21,11,1,-6,-4,3,12,22,31},false,2);
        height = tick.sample({12,5,0,0,0,0,5,11,15,17,17,15},true);
    } else {
        reach = tick.sample({-38,-33,-24,-12,-2,5,7,3,-7,-17,-27,-35},false,7);
        height = tick.sample({12,15,16,15,12,9,4,0,0,0,0,6},true);
    }
    const double forward = origin + walk*9.5*std::cos(phase) + gallop*(reach-origin);
    const double lift = walk*10*swing*swing + gallop*height;
    const double bend = 4 + 6*walk*swing + gallop*(9 - 0.31*std::abs(reach-origin));
    return {forward,lift,-sign*bend};
}
