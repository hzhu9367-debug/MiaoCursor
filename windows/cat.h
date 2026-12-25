#pragma once
#include <algorithm>
#include <cmath>
#include <string>

struct Point { double x=0, y=0; };
enum class Action { idle, move, left, right, middle, drag, load, scroll, volume, shake, dizzy, sleep };
enum class Pattern { solid, tabby, calico, tuxedo };
struct Coat {
    std::wstring name, breed;
    Pattern pattern=Pattern::solid;
    unsigned int coat=0x17161E, shadow=0x0D0C14, mark=0x393745, eyes=0xFFD15D;
    unsigned int nose=0xF5A38F, ear=0x73505B, background=0xF4D781;
};
inline double unit(double x) { return std::clamp(x,0.,1.); }
inline double mix(double a,double b,double t) { return a+(b-a)*t; }
inline double smooth(double a,double b,double x) { double t=unit((x-a)/(b-a));return t*t*(3-2*t); }
inline double angleDelta(double a,double b) { return std::atan2(std::sin(b-a),std::cos(b-a)); }

struct CatPose {
    double time=0, gait=0, tailPhase=0;
    double body=-1.10, face=-0.12, tail=-1.1;
    double stream=0, tipYaw=-1.1;
    double step=0, sprint=0, bank=0, pitch=0;
    double left=0, right=0, drag=0, sit=0, sleep=0;
    double meow=0, dizzy=0, shake=0, curl=0, roll=0, blink=0;
    Point look;
    bool settled=false;
};
struct Paw { double forward,lift,bend; };
struct Stride {
    double turns, step, gallop;
    double shoulder, hip, stretch, arch, head, nod, ear, tailBase, tailTip;
    double shift, compression, airborne, center;
    explicit Stride(const CatPose& p);
    Paw paw(bool fore,double side) const;
};
namespace Gdiplus { class Graphics; }
void drawCat(Gdiplus::Graphics& g,const Coat& coat,const CatPose& p,bool marker,bool muted);
