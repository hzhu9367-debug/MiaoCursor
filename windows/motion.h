#pragma once

#include "cat.h"
#include <limits>
#include <optional>

// All timestamps come from one monotonic clock in seconds. A button edge
// can arrive between frames without advancing the rig or skipping a tap.
class CatMotion {
    static constexpr double never = -std::numeric_limits<double>::infinity();
    struct ShakeDetector {
        std::optional<Point> anchor;
        Point heading;
        double headingTime = never, lastTurn = never;
        int turns = 0;
        std::optional<Action> observe(Point previous, Point point, double now);
    } shake;
    struct Feedback {
        Action action;
        double until;
    };
    std::optional<Point> lastPosition;
    std::optional<Feedback> feedback;
    double lastActivity = never, movingUntil = never;
    int held = 0;
    Point pressOrigin;
    bool dragging = false;

public:
    void reset();
    void volumeChanged(double now);
    // Buttons: left=1, right=2, middle=4. Y increases toward the bottom.
    Action update(double now, Point position, int buttons, bool scrolling);
};

class CatRig {
    struct Joint {
        double value = 0, speed = 0;
        double follow(double target, double rate, double dt, bool angle = false);
    };
    struct WeightTransfer {
        double displacement = 0, velocity = 0, effort = 0;
        void coast(double dt);
        double update(double speed, double dt);
    } load;
    CatPose pose;
    std::optional<double> last;
    Action previous = Action::idle;
    double changedAt = 0, lastMotion = -std::numeric_limits<double>::infinity();
    double direction = -1.1, restingSide = -1, vx = 0, vy = 0, cadence = 0;
    Joint torso{-1.1}, head{-0.12}, tail{-1.1}, walk, run, bank;
    Joint tip{-1.1}, stream;
    Joint left, right, drag, sit, sleep, meow, dizzy, shake, curl, spin;
    double rollGoal = 0, scrollSign = -1, blinkAt = 2.65;
    int blinkNumber = 0;

public:
    // Velocity in logical points/second, scroll in signed radians per frame.
    CatPose sample(Action action, double now, Point velocity, double scroll = 0);
};
