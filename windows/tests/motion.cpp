// clang++ -std=c++17 windows/motion.cpp windows/tests/motion.cpp -o .build/win/motion-test
#include "../motion.h"
#include <cassert>
#include <cstdio>

namespace {
using A = Action;
constexpr double circle = 6.28318530717958647693;

// Corresponding traces live in Tests/MotionTests.swift.
void inputTests() {
    CatMotion cat;
    auto check = [&](A want, double t, double x=0, double y=0, int buttons=0, bool scroll=false) {
        const A result = cat.update(t,{x,y},buttons,scroll);
        assert(result == want);
    };
    check(A::idle,0);
    check(A::idle,6.99,1);
    check(A::sleep,7.01,-1);
    check(A::move,7.02,2);
    check(A::idle,7.2,2);
    check(A::left,8,0,0,1);
    check(A::left,8.01);
    check(A::left,8.19);
    check(A::idle,8.3);
    check(A::right,9,0,0,2);
    check(A::right,9.32,0,0,2);
    check(A::middle,9.33,0,0,3);
    check(A::middle,9.34,0,0,4);
    check(A::left,9.35,0,0,1);
    check(A::left,9.36,3,3,1);
    check(A::drag,9.37,3,4,1);
    check(A::drag,9.38,0,0,1);
    check(A::move,9.39);
    check(A::scroll,10,0,0,0,true);
    check(A::scroll,10.2);
    check(A::idle,10.4);
    cat.volumeChanged(11);
    check(A::volume,11.05);
    check(A::volume,11.41,65);
    check(A::idle,12,65);
    check(A::sleep,19,65);

    cat.reset();
    check(A::idle,0);
    check(A::move,0.06,26,-26);
    check(A::move,0.12,-26,26);
    check(A::shake,0.18,26,-26);
    check(A::shake,0.24,-26,26);
    check(A::dizzy,0.30,26,-26);
    check(A::dizzy,1.25,26,-26);
    check(A::idle,1.5,26,-26);
    check(A::move,2,-26,26);
    check(A::move,2.4,26,-26);
    check(A::move,2.8,-26,26);
    check(A::idle,2.81,-1000);
    check(A::idle,2.82,1000);
    check(A::idle,2.83,-1000);
    check(A::left,2.9,-1000,0,1);
    check(A::left,2.91,1500,0,1);
    cat.reset();
    cat.volumeChanged(0);
    check(A::volume,0.1);
    cat.reset();
    check(A::idle,0.2);

    for (int rate : {30,60,120,144}) {
        cat.reset();
        bool shake = false, dizzy = false;
        for (int i = 0; i <= rate; ++i) {
            const double t = double(i)/rate;
            const A result = cat.update(t,{200,58*std::sin(t*4*circle)},0,false);
            shake |= result == A::shake;
            dizzy |= result == A::dizzy;
        }
        assert(shake && dizzy);
    }
}

void rigTests(int fps) {
    CatRig rig;
    int frame = 0;
    auto pose = rig.sample(A::idle,0,{});
    auto advance = [&](A a, int count, double x=0, double y=0, double wheel=0) {
        while (count-- > 0)
            pose = rig.sample(a,double(++frame)/fps,{x,y},wheel/fps);
    };

    advance(A::move,fps/15,-1350);
    assert(pose.pitch > 0.5);
    advance(A::move,fps/12,-1350);
    assert(Stride(pose).stretch > 2);
    advance(A::move,fps,-1350);
    const double start = pose.gait;
    advance(A::move,fps,-1350);
    assert(std::abs((pose.gait-start)/circle - 3) < 0.1);
    assert(pose.sprint > 0.99 && std::abs(pose.pitch) < 0.01);
    advance(A::move,fps/15);
    assert(pose.pitch < -0.5);
    advance(A::move,fps/20);
    advance(A::idle,fps/12);
    assert(pose.pitch > 0.04 && pose.pitch < 0.3);
    advance(A::idle,fps);
    assert(std::abs(pose.pitch) < 0.001 && pose.settled);
    const double facing = pose.face;
    advance(A::move,1,1350);
    assert(pose.face > facing);

    advance(A::move,fps,60,-800);
    for (int i = 0; i < fps; ++i) {
        const CatPose prev = pose;
        advance(A::move,1,-60,-800);
        assert(std::abs(pose.face-prev.face) < 0.1);
        assert(std::abs(pose.body-prev.body) < 0.1);
        assert(std::abs(pose.tail-prev.tail) < 0.1);
    }
    advance(A::left,fps/6);
    assert(pose.left > 0.9 && pose.right == 0);
    advance(A::drag,1,120);
    assert(pose.left > 0.8 && pose.drag > 0 && pose.drag < 0.2);
    advance(A::drag,fps/4,120);
    assert(pose.left < 0.05 && pose.drag > 0.95);

    for (double sign : {-1.,1.}) {
        const double initial = pose.roll;
        advance(A::scroll,fps,0,0,sign*12);
        assert(pose.curl > 0.95 && sign*(pose.roll-initial) > 4*circle/2);
        advance(A::idle,2*fps);
        const double turns = pose.roll/circle;
        assert(std::abs(turns-std::round(turns)) < 0.001);
        assert(pose.curl < 0.01 && pose.settled);
    }
    advance(A::sleep,2*fps);
    assert(pose.sleep > 0.99 && pose.settled);
    advance(A::move,1,320);
    assert(pose.sleep > 0.8 && !pose.settled);
    advance(A::move,fps/2,320);
    assert(pose.sleep < 0.01 && pose.step > 0.9);
}

void stanceTests() {
    CatPose p;
    p.step = p.sprint = 1;
    for (bool fore : {false,true}) for (double side : {-1.,1.}) {
        p.gait = 0;
        const auto initial = Stride(p).paw(fore,side);
        auto prev = initial;
        int planted = 0;
        for (int i = 1; i <= 1200; ++i) {
            p.gait = circle*i/1200;
            const auto paw = Stride(p).paw(fore,side);
            assert(paw.lift >= 0);
            assert(std::hypot(paw.forward-prev.forward,paw.lift-prev.lift) < 0.16);
            if (paw.lift == 0 && prev.lift == 0) {
                ++planted;
                assert(std::abs(paw.forward-prev.forward+0.1) < 0.00001);
            }
            prev = paw;
        }
        assert(planted >= 298 && planted <= 300);
        assert(std::abs(initial.forward-prev.forward) < 0.00001);
        assert(std::abs(initial.lift-prev.lift) < 0.00001);
    }
}
} // namespace

int main() {
    inputTests();
    for (int rate : {60,120,144}) rigTests(rate);
    stanceTests();
    std::puts("Passed input, gait, weight, yaw, drag, scroll, sleep and paw contact checks.");
}
