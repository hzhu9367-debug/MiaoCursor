// Same 112-unit, y-down drawing space and joint projection as Kitten.swift.
// The caller owns the destination and scale. No frames or poses are cached.
#include "cat.h"
#include <windows.h>
#include <gdiplus.h>
#include <array>
#include <initializer_list>
#include <memory>
#include <optional>
#include <vector>

namespace {
namespace gd = Gdiplus;
using RGBCode = unsigned int;
constexpr double pi = 3.14159265358979323846;
constexpr RGBCode white=0xFFFFFF, ink=0x16131D, orange=0xED8D39, gold=0xFFCA50, pink=0xFF929A;
using std::sin;
using std::cos;
using std::abs;
using std::max;
using std::min;

gd::PointF fp(Point p) { return gd::PointF(float(p.x),float(p.y)); }
Point operator+(Point a,Point b) { return {a.x+b.x,a.y+b.y}; }
Point operator-(Point a,Point b) { return {a.x-b.x,a.y-b.y}; }
Point operator*(Point a,double mul) { return {a.x*mul,a.y*mul}; }
double cross(Point a,Point b) { return a.x*b.y-a.y*b.x; }

struct Path {
    gd::GraphicsPath native{gd::FillModeWinding};
    Point cursor{};
    void move(Point a) { native.StartFigure(); cursor=a; }
    void line(Point a) { native.AddLine(fp(cursor),fp(a)); cursor=a; }
    void cubic(Point a,Point b,Point c) {
        native.AddBezier(fp(cursor),fp(a),fp(b),fp(c));
        cursor=c;
    }
    void quad(Point a,Point b) { cubic(cursor+(a-cursor)*(2./3),b+(a-b)*(2./3),b); }
    void close() { native.CloseFigure(); }
    Path() = default;
    Path(double x,double y,double rx,double ry) { oval(x,y,rx,ry); }
    void oval(double x,double y,double rx,double ry) {
        native.AddEllipse(float(x-rx),float(y-ry),float(rx*2),float(ry*2));
    }
};

struct Saved {
    gd::Graphics& g;
    gd::GraphicsState state;
    explicit Saved(gd::Graphics& g):g(g),state(g.Save()) {}
    ~Saved() { g.Restore(state); }
    Saved(const Saved&)=delete;
};

gd::Color color(RGBCode c,double alpha) {
    return gd::Color((static_cast<unsigned>(unit(alpha)*255+0.5)<<24) | (c&0xffffff));
}

struct Canvas {
    gd::Graphics& g;
    double alpha=1;
    void fill(const Path& path,RGBCode rgb,double opacity=1) {
        if(alpha*opacity < 0.001) return;
        gd::SolidBrush brush(color(rgb,alpha*opacity));
        g.FillPath(&brush,&path.native);
    }
    void stroke(const Path& path,RGBCode rgb,double width,double opacity=1) {
        if(alpha*opacity<0.001) return;
        gd::Pen pen(color(rgb,alpha*opacity),float(width));
        pen.SetLineJoin(gd::LineJoinRound);
        pen.SetLineCap(gd::LineCapRound,gd::LineCapRound,gd::DashCapRound);
        g.DrawPath(&pen,&path.native);
    }
    void oval(double x,double y,double rx,double ry,RGBCode rgb,double opacity=1) {
        if(rx<=0 || ry<=0 || alpha*opacity<0.001) return;
        gd::SolidBrush brush(color(rgb,alpha*opacity));
        g.FillEllipse(&brush,float(x-rx),float(y-ry),float(2*rx),float(2*ry));
    }
    void clip(const Path& path) { g.SetClip(&path.native,gd::CombineModeIntersect); }
    void translate(double x,double y) { g.TranslateTransform(float(x),float(y)); }
    void rotate(double angle) { g.RotateTransform(float(angle*180/pi)); }
    void scale(double x,double y) { g.ScaleTransform(float(x),float(y)); }
    void text(const wchar_t* str,double x,double baseline,double size,RGBCode rgb) {
        gd::GraphicsPath glyphs;
        const auto* family=gd::FontFamily::GenericSansSerif();
        if (!family) return;
        gd::StringFormat fmt(gd::StringFormat::GenericTypographic());
        fmt.SetAlignment(gd::StringAlignmentCenter);
        auto units=family->GetEmHeight(gd::FontStyleBold);
        double top=baseline-(units? size*family->GetCellAscent(gd::FontStyleBold)/units:size);
        glyphs.AddString(str,-1,family,gd::FontStyleBold,float(size),fp({x,top}),&fmt);
        gd::SolidBrush brush(color(rgb,alpha));
        g.FillPath(&brush,&glyphs);
    }
};

// Both arcs share the bend tangent. Distances along the spine determine
// fur thickness and a single continuous cap rounds off the tuft.
struct Tail {
    Path silhouette,tip,stripe,cap,root;
    Tail(const CatPose& p,const Stride& stride,Point hip,double centerX,double tuck) {
        const double x=hip.x,y=hip.y,phase=p.tailPhase;
        const double rear=-sin(p.body),mid=mix(rear,-sin(p.tail),0.56);
        const double trail=mix(mid,-sin(p.tipYaw),0.60);
        const double low=max(tuck,p.sit),stream=p.stream,quiet=1-0.65*stream;
        const double drop=(1-low)*smooth(0.685,0.96,cos(p.body));
        const double sway=4.5*sin(phase-0.56)*quiet;
        const double curl=7.3*sin(phase-1.62)*quiet+2.2*cos(0.47*phase);
        const double lift=stride.tailTip-0.65*stride.hip*stream;
        auto room=[](double value) {
            const double d=value-56;
            return abs(d)<43?value:56+(d<0?-1:1)*(43+5*std::tanh((abs(d)-43)/5));
        };
        const double side=mix(mid,rear,low);
        const double unfold=smooth(0,0.42,low),settle=smooth(0.23,0.77,low),wrap=smooth(0.61,1,low);
        auto fold=[&](double standing,double up,double down,double rest) {
            return mix(mix(mix(standing,up,unfold),down,settle),rest,wrap);
        };
        const Point base{x+rear*mix(17,13,stream),y+mix(-4+0.63*stride.tailBase,1.5,low)};
        const double bendX=x+mid*mix(25,19.5,stream)+sway+3*p.bank;
        const double bendY=y-mix(26,12.6,stream)+0.45*lift+0.42*stride.tailBase+13*drop;
        const Point bend{room(fold(bendX,x+side*21,x+side*22,x+side*18)),fold(bendY,y-12,y+1,80-2*p.sit)};
        const Point tangent{fold(mix(0.35*sway,4.6*mid,stream),side*5,side*6,-side*5),
                            fold(-mix(11,5.4,stream)*(1-0.55*drop),-5.5,5,7.5)};
        const double endX=x+trail*mix(11,36,stream)+curl+4*p.bank;
        const double endY=y-mix(41,24.5,stream)+2.1*sin(phase-0.9)+lift+mix(33,21.5,stream)*drop;
        const double restX=centerX+side*mix(-8,9,p.sit);
        const Point last{room(fold(endX,x+side*34,x+side*26,restX)),fold(endY,y-24,y+20,82+3*p.sit)};
        const double hookX=mix(last.x+8*trail,mix(bend.x,last.x,0.52),stream);
        const double hookY=last.y+mix(-3.7+1.9*sin(phase-1.95),1.65-0.49*stride.tailTip,stream);
        Point hook{room(fold(hookX,x+side*28,x+side*34,restX+side*10)),fold(hookY,y-23,y+15,88+3*p.sit)};
        // Keep the tip tangent pointing out while the tail unfolds after a turn.
        const Point v=last-bend;
        const double along=((last.x-hook.x)*v.x+(last.y-hook.y)*v.y)/max(1.,v.x*v.x+v.y*v.y);
        hook=hook-v*max(0.,0.12-along);
        const double limit=min(1.,0.62*std::hypot(v.x,v.y)/max(0.01,std::hypot(last.x-hook.x,last.y-hook.y)));
        hook=last+(hook-last)*limit;
        const double r=3.5+0.72*low,baseRadius=5.65+0.72*low;
        cap.oval(last.x,last.y,r,r);
        root.oval(x,y,baseRadius,baseRadius);

        std::array<Point,25> spine,left,right;
        std::array<double,25> lengths;
        spine[0]=hip;
        lengths[0]=0;
        auto arc=[&](int first,Point b,Point c,Point d) {
            const Point a=spine[first];
            for(int i=1;i<=12;i++) {
                const double u=i/12.,v=1-u;
                const Point q=a*(v*v*v)+b*(3*v*v*u)+c*(3*v*u*u)+d*(u*u*u);
                const Point delta=q-spine[first+i-1];
                lengths[first+i]=lengths[first+i-1]+std::hypot(delta.x,delta.y);
                spine[first+i]=q;
            }
        };
        arc(0,base,bend-tangent,bend);
        arc(12,bend+tangent,hook,last);
        const double length=max(0.001,lengths.back());
        for(int i=0;i<=24;i++) {
            const Point d=spine[min(i+1,24)]-spine[max(0,i-1)];
            const double s=lengths[i]/length;
            const double width=5.65-1.27*smooth(0,0.65,s)-0.88*smooth(0.78,1,s)+0.72*low;
            const double scale=width/max(0.001,std::hypot(d.x,d.y));
            const Point n{-d.y*scale,d.x*scale};
            left[i]=spine[i]+n;
            right[i]=spine[i]-n;
        }
        auto band=[&](Path& path,int from,int to) {
            path.move(left[from]);
            for(int i=from+1;i<=to;i++) path.line(left[i]);
            path.line(right[to]);
            for(int i=to-1;i>=from;i--) path.line(right[i]);
            path.close();
        };
        band(silhouette,0,24);
        band(tip,19,24);
        band(stripe,13,15);
    }
};

// Skull space, from the crown down each side of the head to the chin.
// The ear insets pivot with their rims, and each visible eye is projected
// onto its local plane as the muzzle turns away.
struct Head {
    struct Ear {
        Point tip;
        Path inside;
        double visibility;
    };
    struct Eye { double x,y,scale; };
    Path silhouette;
    std::array<Ear,2> ears;
    std::array<Eye,2> eyes;
    double noseX,noseY,profile,taper,visibility;

    Head(const CatPose& p,const Stride& stride,double run,double sway) {
        const double yaw=sin(p.face),depth=cos(p.face),t=p.time;
        const double turn=yaw*yaw;
        const double side=turn*smooth(-0.62,0,depth);
        taper=smooth(0.14,0.90,turn)*smooth(-0.60,-0.06,depth);
        profile=side;
        visibility=smooth(-0.34,0.04,depth);
        noseX=yaw*(14.55+1.90*smooth(0.16,0.78,turn));
        noseY=7.8-3.55*side+p.look.y-0.60*taper;
        const Point crown{-1.75*yaw,-16.2+1.2*run};
        const Point chin{(8.3-0.85*taper)*yaw,17.45-0.85*turn+0.5*p.sleep-4.4*taper};
        silhouette.move(crown);
        for(int i=0;i<2;i++) {
            const double s=i==0?-1:1;
            const double u=s*yaw,farSide=smooth(-0.15,1,u),nearSide=smooth(0,1,-u);
            const double forward=side*farSide;
            const double arc=smooth(0.24,0.76,u),nape=taper*nearSide;
            auto pt=[&](double x,double y) -> Point { return {s*x,y}; };
            const double beat=t*2.1+(s<0?0.7:3.7);
            const double flick=std::pow(max(0.,cos(beat)),14)*sin(t*23+2*s)*(1-p.sleep)*(1-run);
            const double tipX=17.9-8*farSide-3.7*nearSide-1.8*u*run+1.55*flick+1.1*p.sleep;
            const double tipY=-26.4+1.85*farSide+0.4*nearSide+(2.75-1.76*farSide)*run+2.3*p.sleep+0.67*stride.ear
                +0.5*sin(t*2.4+s)+1.5*flick+1.1*s*sway;
            const double inner=7-5.35*farSide-2.7*nearSide;
            const double rim=20.18-5.56*farSide+0.30*nearSide;
            const double rootY=-8.4-4.25*farSide,innerY=-15.25+1.1*run;
            const double temple=mix(21.65-2.85*farSide-0.48*nearSide-0.87*nape,20.0,arc);
            const double cheek=21.62+0.93*forward-0.70*nearSide;
            // Three tangent 30-degree cubics form the profile quarter ellipse.
            const double cx=s*chin.x,rx=temple-cx,ry=chin.y+1.25;
            auto jaw=[&](double x,double y,double ax,double ay,double nx,double ny) -> Point {
                return pt(mix(x,cx+ax*rx,arc)+(nx-x)*nape, mix(y,ay*ry-1.25,arc)+(ny-y)*nape);
            };
            const std::array<Point,25> half={{
                crown,{crown.x+s*2.8,crown.y},pt(inner-2,innerY-0.6),pt(inner,innerY),
                pt(inner+2.1,innerY-2.1),pt(tipX-3.7,tipY+0.5),pt(tipX-1,tipY),
                pt(tipX+0.8,tipY-0.42),pt(tipX+1.45,tipY+0.5),pt(tipX+1.91,tipY+2.35),
                pt(tipX+2.8+0.8*farSide,tipY+5.6),pt(rim+0.33-2.8*farSide,rootY-3.8),pt(rim,rootY),
                pt(rim+0.85+1.44*farSide,rootY+2.2),pt(temple-(0.14+0.37*farSide)*(1-arc),-3.7-2*arc),pt(temple,-1.25),
                jaw(temple+0.12+0.3*farSide,0.85, 1,0.17554, 20.4,0.47),
                jaw(cheek+0.54-0.68*forward,2.8-0.55*forward, 0.9538,0.34798, 19.64,2.37),
                jaw(cheek,4.85, 0.86603,0.5, 19.1,3.98),
                jaw(cheek-1.14+1.41*forward,9.20, 0.77826,0.65202, 17.4,7.75),
                jaw(16.90+4.35*forward,12.43-0.76*forward, 0.65202,0.77826, 13.66,10.2),
                jaw(11.48+5.5*forward,14.9-0.96*forward, 0.5,0.86603, 8,11.1),
                jaw(7.91+5.9*forward,16.53-0.96*forward, 0.34798,0.9538, 4,11.75),
                pt(cx+mix(4.15-1.42*forward,0.17554*rx,arc),chin.y),chin
            }};
            if(i==0) {
                for(int j=1;j<25;j+=3) silhouette.cubic(half[j],half[j+1],half[j+2]);
            } else {
                for(int j=23;j>=2;j-=3) silhouette.cubic(half[j],half[j-1],half[j-2]);
            }
            auto& inset=ears[i].inside;
            inset.move(pt(tipX-0.9,tipY+5.4));
            inset.quad(pt(tipX+1.45,tipY+7),pt(rim-2.1,rootY-0.12));
            inset.quad(pt(rim-6,rootY-3.5),pt(inner+2.7,innerY+1.9));
            inset.quad(pt(tipX-3.6,tipY+6.7),pt(tipX-0.9,tipY+5.4));
            ears[i].tip=pt(tipX,tipY);
            ears[i].visibility=smooth(0,0.66,depth-0.79*u);

            const double az=p.face+s*0.5,facing=cos(az);
            const double projection=smooth(0.065+0.045*farSide,0.46+0.16*farSide,facing);
            const double radius=20.05-6.62*nearSide*side-(5.09-1.32*turn)*farSide;
            const double offset=1.68*smooth(0.15,0.58,-u)*(1-smooth(0.61,1,-u));
            const double retreat=smooth(0.30,0.55,u);
            const double eyeX=(radius+1.40*smooth(0.42,0.84,u))*sin(az)+s*offset-4.0*taper*yaw-s*0.82*retreat;
            const double eyeY=2.16+1.45*p.look.y+1.29*u+1.2*p.sleep-0.62*taper;
            const double width=projection*(0.65+0.35*smooth(0.05,0.85,facing))*(1-0.10*retreat);
            eyes[i]={eyeX,eyeY,width};
        }
        silhouette.close();
    }
};

// Both raised feet share the same local paths. Mirroring the entire wrist
// keeps the asymmetry and toe rotations attached to the correct leg.
struct LiftedPaw {
    struct Toe { double x,y,rx,ry,angle; };
    static constexpr std::array<Toe,4> toes={{
        {-5.25,-1.67,1.32,1.86,-0.44},{-1.94,-4.12,1.44,1.94,-0.23},
        {1.8,-4.36,1.44,1.96,0.18},{5.16,-1.80,1.33,1.87,0.40}
    }};
    Path contour,pad;
    static Point target(Point foot,Point head,double side,double h,double both,double time) {
        const double rise=smooth(0.12,1,h),turn=smooth(0.30,1,h);
        const double flex=sin(5.2*time+0.44*side);
        const double span=27.85-0.35*both+0.60*flex;
        const double reach=mix(foot.x,head.x+side*span,smooth(0.02,0.85,h));
        const double arc=side*4.8*4*turn*(1-turn);
        const double lift=4.2+0.85*flex+both*(0.85+1.30*side);
        return {mix(reach,std::clamp(reach+arc,12.,100.),rise),mix(foot.y,head.y+lift,rise)};
    }
    LiftedPaw() {
        contour.move({-8.0,0.6});
        contour.cubic({-8.9,-2.6},{-7.9,-5.9},{-5.1,-5.65});
        contour.cubic({-4.4,-8.3},{-1.8,-8.85},{-0.22,-7.25});
        contour.cubic({1.5,-9.45},{4.7,-8.4},{5.04,-5.65});
        contour.cubic({7.9,-5.8},{9.04,-2.55},{8.08,0.9});
        contour.cubic({7.55,3.2},{6.20,4.6},{5.0,6.25});
        contour.cubic({2.7,8.52},{-2.7,8.52},{-5.05,6.25});
        contour.cubic({-6.8,4.48},{-7.5,3.15},{-8.0,0.6});
        contour.close();

        pad.move({0,-1.4});
        for(double s:{1.,-1.}) {
            const Point a{1.87*s,-1.4},b{2.02*s,0.09},c{3.28*s,1.11};
            const Point d{5.7*s,3.1},e{3.6*s,5.86},f{1.34*s,4.83};
            if(s>0) {
                pad.cubic(a,b,c);
                pad.cubic(d,e,f);
                pad.cubic({0.4,4.46},{-0.4,4.46},{-1.34,4.83});
            } else {
                pad.cubic(e,d,c);
                pad.cubic(b,a,{0,-1.4});
            }
        }
        pad.close();
    }
};

// Skin the forelimb and haunch with separately curved sides. The pad spreads
// with load and rotates independently of the wrist, even in profile.
struct Leg {
    Path silhouette,sock,crease;
    Point foot{};
    bool front=false;
    double proximity=0,raised=0;
    void build(Point root,Point toeCenter,bool fore,double side,double facing,double depth,
               Paw paw,double liftPaw,double tuck,double grip) {
        foot=toeCenter; front=fore; raised=liftPaw;
        proximity=smooth(-10,8,depth);
        const double dx=foot.x-root.x,dy=foot.y-root.y;
        const double length=std::hypot(dx,dy),angle=std::atan2(-dx,dy);
        const double cosine=cos(angle),sine=sin(angle);
        const double active=smooth(3,14,length)*(1-raised)*(1-tuck)*(1-grip);
        const double forward=facing*active,spread=(1-abs(facing))*side*active;
        const double lift=smooth(0,12,paw.lift),plant=(1-smooth(0,6,paw.lift))*active;
        const double reach=smooth(13,31,length),bend=paw.bend*forward;
        const double shoulder=mix(5.8,front?10.4:11.3,active)-1.6*active*abs(sine);
        const double knee=(front?0.21:0.36)*bend-0.5*spread+raised*side*3;
        const double wrist=(front?-1.6:-2.2)*forward*(1-0.55*reach)-0.28*spread;
        const double ankle=mix(5.3,front?5.7:6.05,active);
        const double waistY=length*(front?0.62:0.65),rootY=length*0.09;
        auto leg=[&](double u,double v) -> Point {
            double x=root.x+cosine*u-sine*v,y=root.y+sine*u+cosine*v;
            if (raised>0) {
                const double t=unit(v/max(1.,length)),sweep=4*t*(1-t)*raised;
                x=std::clamp(x+side*6.0*sweep,4.,108.);
                y+=1.6*sweep;
            }
            return {x,y};
        };
        const double level=smooth(0.04,0.86,cosine);
        const double toeAngle=angle*(1-level*(0.61*plant+0.16*active*(1-lift)))+forward*lift*0.12;
        const double ca=cos(toeAngle),sa=sin(toeAngle);
        const double protrude=0.98*forward*(1-0.66*reach)+0.32*spread;
        const double width=mix(5.2,front?5.9:6.15,active)+0.75*plant;
        const double height=5.25+active*0.55-0.57*plant;
        auto pad=[&](double u,double v) -> Point {
            const double x=u*width+protrude,y=v*height;
            return {foot.x+ca*x-sa*y,foot.y+sa*x+ca*y};
        };
        const auto top=leg(0,rootY-shoulder*0.56);
        silhouette.move(top);
        for (double s:{1.,-1.}) {
            const double leading=(1+s*forward)*0.5;
            const auto upper=leg(s*shoulder,rootY);
            const auto topControl=leg(s*shoulder*0.66,rootY-shoulder*0.56);
            const auto upperControl=leg(s*shoulder-0.16*knee,rootY-shoulder*0.29);
            const double waistX=wrist+s*ankle;
            const auto waist=leg(waistX,waistY);
            const auto belly=leg(s*shoulder+0.32*knee,length*(front?0.32:0.39));
            const double slope=s*(front?1.25:1.95)*(1-leading)+0.7*forward;
            const auto taper=leg(waistX+slope,waistY-length*0.15);
            const auto wristControl=leg(waistX-slope,waistY+length*0.15);
            const auto toeControl=pad(s,-0.64-leading*0.21);
            const auto toe=pad(s,0.02),round=pad(s,0.70),sole=pad(s*0.56,1);
            if (s>0) {
                silhouette.cubic(topControl,upperControl,upper);
                silhouette.cubic(belly,taper,waist);
                silhouette.cubic(wristControl,toeControl,toe);
                silhouette.cubic(round,sole,pad(0,1));
            } else {
                silhouette.cubic(sole,round,toe);
                silhouette.cubic(toeControl,wristControl,waist);
                silhouette.cubic(taper,belly,upper);
                silhouette.cubic(upperControl,topControl,top);
            }
        }
        silhouette.close();
        sock.move(pad(-1.55,-0.45));
        sock.cubic(pad(-0.62,-1.1),pad(0.42,-0.16),pad(1.55,-0.52));
        sock.line(pad(1.55,1.5)); sock.line(pad(-1.55,1.5)); sock.close();
        const double edge=(front?-1.:1.)*facing;
        const auto start=leg(knee*0.16+edge*shoulder*0.94,length*0.29);
        const auto tip=leg(wrist+edge*ankle*0.97,waistY+length*0.12);
        const double bow=wrist*0.5+edge*shoulder*0.78;
        crease.move(start);
        crease.quad(leg(bow+1.1*edge,length*0.45),tip);
        crease.quad(leg(bow-0.6*edge,length*0.45),start);
        crease.close();
    }
};

// GDI+ has no vector union that preserves the outline's original precision.
// Locate the exposed crossings of the six clockwise contours, then attach
// small, tangent fillets. Interior crossings never affect the silhouette.
struct Contour {
    std::vector<Point> points;
    void flatten(const Path& path) {
        std::unique_ptr<gd::GraphicsPath> copy(path.native.Clone());
        if (!copy || copy->Flatten(nullptr,0.09f)!=gd::Ok) return;
        int n=copy->GetPointCount();
        if (n<3) return;
        std::vector<gd::PointF> raw(n);
        if (copy->GetPathPoints(raw.data(),n)!=gd::Ok) return;
        points.reserve(n);
        for (auto p:raw) points.push_back({p.X,p.Y});
        if (points.front().x==points.back().x && points.front().y==points.back().y)
            points.pop_back();
    }
    bool inside(Point p) const {
        if(points.empty()) return false;
        bool in=false;
        Point a=points.back();
        for (Point b:points) {
            if ((a.y>p.y)!=(b.y>p.y) && p.x < a.x+(b.x-a.x)*(p.y-a.y)/(b.y-a.y)) in=!in;
            a=b;
        }
        return in;
    }
    Point along(Point p,int edge,int direction,double distance) const {
        int n=int(points.size()),i=direction<0?edge:(edge+1)%n;
        for(int k=0;k<min(n,9);k++,i=(i+n+direction)%n) {
            const Point delta=points[i]-p;
            const double length=std::hypot(delta.x,delta.y);
            if(length>=distance) return p+delta*(distance/length);
            distance-=length;
            p=points[i];
        }
        return p;
    }
};

void joinLegs(Path& out,const Path& body,const Path& rump,const std::array<Leg,4>& legs,double centerY) {
    std::array<Contour,6> contours;
    contours[0].flatten(body); contours[1].flatten(rump);
    for(int i=0;i<4;i++) contours[i+2].flatten(legs[i].silhouette);
    for(int a=0;a<5;a++) for(int b=a+1;b<6;b++) {
        const auto& A=contours[a].points;
        const auto& B=contours[b].points;
        for(int i=0,na=int(A.size());i<na;i++) {
            const Point start=A[i],end=A[(i+1)%na],u=end-start;
            const double l=min(start.x,end.x),r=max(start.x,end.x);
            const double t=min(start.y,end.y),bottom=max(start.y,end.y);
            if(bottom<centerY-3) continue;
            for(int j=0,nb=int(B.size());j<nb;j++) {
                const Point other=B[j],last=B[(j+1)%nb];
                if(max(other.y,last.y)<t || min(other.y,last.y)>bottom ||
                   max(other.x,last.x)<l || min(other.x,last.x)>r) continue;
                const Point v=last-other;
                const double det=cross(u,v);
                if(abs(det)<1e-7) continue;
                const double s=cross(other-start,v)/det,h=cross(other-start,u)/det;
                if(s<0 || s>=1 || h<0 || h>=1) continue;
                const Point p=start+u*s;
                const double turn=std::atan2(abs(det),u.x*v.x+u.y*v.y);
                const double radius=4.7*smooth(0.13,1.32,turn)*smooth(centerY-3,centerY+5,p.y);
                if(radius<0.04) continue;
                bool hidden=false;
                for(int k=0;k<6;k++) if(k!=a && k!=b && contours[k].inside(p)) { hidden=true;break; }
                if(hidden) continue;
                const Point from=det<0?contours[a].along(p,i,-1,radius):contours[b].along(p,j,-1,radius);
                const Point to=det<0?contours[b].along(p,j,1,radius):contours[a].along(p,i,1,radius);
                const Point da{(from.y-p.y)*0.45,(p.x-from.x)*0.45};
                const Point db{(p.y-to.y)*0.45,(to.x-p.x)*0.45};
                out.move(from); out.quad(p,to);
                out.line(to+db); out.line(p+da+db); out.line(from+da); out.close();
            }
        }
    }
}
} // namespace

void drawCat(Gdiplus::Graphics& g,const Coat& coat,const CatPose& p,bool marker,bool muted) {
    Saved original(g);
    g.SetSmoothingMode(gd::SmoothingModeAntiAlias);
    g.SetPixelOffsetMode(gd::PixelOffsetModeHalf);
    g.SetCompositingMode(gd::CompositingModeSourceOver);
    Canvas c{g};
    const Stride stride(p);
    const RGBCode fur=coat.coat,dark=coat.shadow,patch=coat.mark,eyes=coat.eyes;
    const bool solid=coat.pattern==Pattern::solid,tabby=coat.pattern==Pattern::tabby;
    const bool calico=coat.pattern==Pattern::calico,tuxedo=coat.pattern==Pattern::tuxedo;
    const RGBCode pawPink=tabby?0xA63944:pink;
    const double t=p.time,nap=p.sleep,ball=p.curl,flop=p.dizzy,tuck=1-(1-nap)*(1-ball);
    const double grab=p.drag,sit=p.sit,shake=p.shake,talk=muted?0.:p.meow;
    const double wave=sin(t*3.04)*(1-p.step),run=p.sprint*p.step*(1-tuck)*(1-sit);
    const double raisedMax=max(p.left,p.right),both=min(p.left,p.right);
    const double support=smooth(0.05,0.95,raisedMax);
    const double yaw=p.body-(0.38*support+0.12*both)*sin(p.body);
    const double f=sin(yaw),z=cos(yaw),sway=sin(t*35)*shake;
    const double x0=54+stride.shift*f+3*sway,y0=63+wave+stride.center+5*nap+5*sit;
    const double stretch=stride.stretch,side=abs(f),centerY=y0+1;
    const double lookX=sin(p.face);
    const double headX=x0+f*(20+stretch*0.84)*(1-0.30*ball)+1.9*lookX+1.7*sway+1.4*(p.left-p.right);
    const double headY=48.5+6*z+0.75*wave+stride.head+run*1.4+16*nap+6*ball+6*grab-talk*3.5-1.1*support-2.2*both;
    const double blink=max({nap,p.blink,talk*smooth(-0.7,0.25,sin(t*12))});
    std::array<Leg,4> legs;
    std::optional<LiftedPaw> pawArt;
    if(raisedMax>0.08) pawArt.emplace();
    int legIndex=0;
    for(bool fore:{false,true}) for(double sign:{-1.,1.}) {
        const double front=fore?1.:-1.;
        const auto paw=stride.paw(fore,sign);
        const double raise=fore?(sign<0?p.left:p.right):0;
        const double shoulder=front*(13+stretch*0.88)*(1-0.28*sit),width=sign*8.5;
        const double bx=x0+f*shoulder+z*width;
        const double rootY=centerY-stride.center+(fore?stride.shoulder:stride.hip);
        const double by=rootY+0.34*(z*shoulder-f*width)+2.2*front;
        const double footU=mix(paw.forward-stride.shift,front*9,tuck),footV=width*(1-0.42*tuck);
        double fx=x0+f*footU+z*footV;
        double fy=mix(86-paw.lift+0.35*(z*footU-f*footV),y0+7,tuck);
        if(fore) {
            const double reach=mix(1,0.2,raise);
            fx=mix(fx,headX+sign*5+f*9,grab*reach);
            fy=mix(fy,headY+25+2*sin(t*10),grab*reach);
            if(raise>0) {
                const Point lifted=LiftedPaw::target({fx,fy},{headX,headY},sign,raise,both,t);
                fx=lifted.x;
                fy=lifted.y;
            }
        } else {
            fx+=4.6*sign*both;
            fy+=5.5*both;
            fx=mix(fx,x0-f*9+z*width,sit);
            fy=mix(fy,84,sit);
        }
        legs[legIndex++].build({bx,by},{fx,fy},fore,sign,f,z*shoulder-f*width,paw,raise,tuck,fore?grab:0);
    }

    const Point hip{x0-sin(p.body)*(16+0.82*stretch+5*support),y0-z*6+1+stride.hip-stride.center};
    const Tail tail(p,stride,hip,x0,tuck);
    auto tailMarks=[&]() {
        if(!solid) c.fill(tail.tip,patch);
        if(tabby) c.fill(tail.stripe,patch);
    };
    const double rx=17+side*(12.5+stretch)+3*nap-3*sit;
    const double ry=15.7+2*(1-side)+2*nap+2*sit-0.32*stretch+0.7*wave;
    const double tilt=0.74*f*(stride.shoulder-stride.hip);
    const double bow=stride.arch*(0.4+0.6*side),broad=0.552285+0.10*run;
    auto rib=[&](double x,double y,double curve) -> Point {
        return {x0+rx*x,centerY+tilt*x+ry*y-curve*bow};
    };
    Path torso;
    torso.move(rib(0,-1,1));
    torso.cubic(rib(broad,-1,1),rib(1,-broad,0),rib(1,0,0));
    torso.cubic(rib(1,broad,0),rib(broad,1,1.3),rib(0,1,1.3));
    torso.cubic(rib(-broad,1,1.3),rib(-1,broad,0),rib(-1,0,0));
    torso.cubic(rib(-1,-broad,0),rib(-broad,-1,1),rib(0,-1,1));
    torso.close();
    const double haunchX=x0-f*(12+0.82*stretch);
    const double haunchY=centerY-0.5-4*z+stride.hip-stride.center-0.42*bow;
    const Path second(haunchX,haunchY,15+nap*3,ry-1);
    Path joins;
    joinLegs(joins,torso,second,legs,centerY);

    const Head skull(p,stride,run,sway);
    auto stripes=[&](double x,double y,double bottom) {
        Path stripe;
        stripe.move({x-3,y}); stripe.quad({x+1,bottom},{x+4,y});
        c.fill(stripe,patch);
    };
    auto clipTorso=[&](const Path* raisedArm=nullptr) {
        Path mask;
        if(raisedArm) mask.native.AddPath(&raisedArm->native,FALSE);
        mask.native.AddPath(&torso.native,FALSE);
        mask.native.AddPath(&second.native,FALSE);
        if(raisedArm) mask.native.AddPath(&tail.silhouette.native,FALSE);
        c.clip(mask);
    };
    auto markings=[&]() {
        if(!tabby && !calico) return;
        Saved clip(g);
        clipTorso();
        if(tabby) {
            for(double n:{-1.,0.,1.}) {
                const double x=x0-f*(8+stretch*0.6)+n*(7+0.35*stretch);
                const double y=centerY+tilt*(x-x0)/rx-bow;
                stripes(x,y-ry-5,y+10);
            }
        } else if(calico) {
            c.oval(x0-f*(5+0.35*stretch),centerY-11-bow,11+0.4*stretch,13,patch);
            c.oval(haunchX-f*9,haunchY-5.5+4*z,11,11,orange);
        }
    };
    auto face=[&]() {
        c.clip(skull.silhouette);
        if(calico) {
            c.oval(skull.ears[0].tip.x-1,-13,16,16,orange);
            c.oval(skull.ears[1].tip.x+1,-12,18,18,patch);
        } else if(tabby) {
            for(double i:{-1.,0.,1.}) {
                const double x=lookX*5.5+i*6.4,top=-16.5+run*1.1+abs(i)*1.65+1.8*max(0.,i*lookX);
                Path stripe;
                stripe.move({x-2.6,top});
                stripe.quad({x+0.6,1.1-abs(i)*4},{x+2.6,top});
                c.fill(stripe,patch);
            }
        }
        const double faceVis=skull.visibility;
        if(tuxedo && faceVis>0.001) {
            const double cut=skull.taper,bridge=skull.noseX*(0.91+0.09*cut);
            const double base=(11.4+2.8*cut)*lookX,width=10.6-3.9*cut;
            const double hem=12.15-3*cut,bend=15-5*cut,bottom=20-4.4*cut;
            Path bib;
            bib.move({bridge,-2});
            bib.cubic({bridge-3,5},{skull.noseX-4,7},{base-width,hem});
            bib.cubic({base-bend,hem+2.85},{base-6,bottom},{base,bottom});
            bib.cubic({base+6,bottom},{base+bend,hem+2.85},{base+width,hem});
            bib.cubic({skull.noseX+4,7},{bridge+3,5},{bridge,-2});
            c.fill(bib,white,faceVis);
        }
        for(const auto& ear:skull.ears) c.fill(ear.inside,coat.ear,ear.visibility);
        for(const auto& eye:skull.eyes) {
            if(eye.scale<=0.015) continue;
            Saved eyeTransform(g);
            c.translate(eye.x,eye.y);
            c.scale(eye.scale,0.18+0.82*smooth(0,0.43,eye.scale));
            const double size=5.93+0.52*max({grab,shake,raisedMax});
            const double open=(1-blink)*(1-flop);
            if(open>0.015) {
                Saved lid(g);
                c.scale(1,open);
                c.oval(0,0,size+0.65,size+1.12,ink);
                c.oval(0,0,size,size+0.43,eyes);
                const double pupil=p.look.x*0.81+lookX*0.67;
                c.oval(pupil,p.look.y*0.65,4.02,4.99,ink);
                c.oval(pupil-1.36,-2.38+p.look.y*0.65,1.34,1.34,white);
            }
            if(blink>0.01) {
                Path lid;
                lid.move({-5,0}); lid.quad({0,4*blink-9*talk},{5,0});
                c.stroke(lid,(solid||tuxedo)?eyes:ink,2.6*blink);
            }
            if(flop>0.01) {
                Path crossEyes;
                crossEyes.move({-3,-3}); crossEyes.line({3,3});
                crossEyes.move({-3,3}); crossEyes.line({3,-3});
                c.stroke(crossEyes,(solid||tuxedo)?eyes:ink,2.6*flop);
            }
        }
        if(faceVis>0.001) {
            const double nx=skull.noseX,ny=skull.noseY;
            const double snout=1-0.33*skull.profile;
            {
                Saved muzzle(g);
                c.translate(nx,ny); c.scale(snout,1);
                Path nose;
                nose.move({-2.18,0.15});
                nose.cubic({-2.6,-1.36},{2.6,-1.36},{2.18,0.15});
                nose.cubic({1.9,0.97},{0.57,2.17},{0,2.17});
                nose.cubic({-0.57,2.17},{-1.9,0.97},{-2.18,0.15});
                c.fill(nose,coat.nose,faceVis);
            }
            if(talk>0.01) {
                c.oval(nx,ny+5.1,4.5*talk,(3.6+sin(t*17))*talk,ink,faceVis);
                c.oval(nx,ny+6,3.4*talk,(2+sin(t*17)*0.6)*talk,pink,faceVis);
            }
        }
    };

    c.oval(54,86,44*nap,9*nap,gold,nap);
    {
        Saved bodyPose(g);
        const double compress=1-ball*0.23-flop*0.05;
        c.translate(54,58); c.rotate(p.roll-(pi/2-sin(13*t)*0.10)*flop);
        c.scale(compress,compress); c.translate(-54,-58);
        // White outside stroke first, then the depth-sorted color pass.
        for(bool outline:{true,false}) {
            auto body=[&](const Path& part,RGBCode rgb) {
                if(outline) c.stroke(part,white,4.8);
                c.fill(part,outline?white:rgb);
            };
            auto sock=[&](const Leg& l,double alpha) {
                if(!outline && tuxedo) {
                    Saved clip(g);
                    c.clip(l.silhouette);
                    c.fill(l.sock,white,alpha*(1-tuck)*(1-smooth(0.22,0.61,l.raised)));
                }
            };
            body(tail.silhouette,fur);
            body(tail.cap,solid?fur:patch);
            if(!outline) tailMarks();
            if(joins.native.GetPointCount()>0) body(joins,fur);
            for(const auto& l:legs) {
                body(l.silhouette,dark);
                sock(l,1);
            }
            body(torso,fur); body(second,fur);
            if(!outline) {
                markings();
                for(const auto& l:legs) if(l.proximity>0.001) {
                    c.fill(l.silhouette,fur,l.proximity*(1-tuck));
                    const double contrast=solid?0.15:0.45;
                    c.fill(l.crease,solid?white:dark,contrast*l.proximity*(1-tuck)*(1-l.raised)*(1-grab)*side);
                    sock(l,l.proximity);
                }
                // Project a lifted foreleg over the chest, behind the face.
                for(const auto& l:legs) if(l.front && l.raised>0.20) {
                    const double lift=smooth(0.20,0.74,l.raised);
                    Saved arm(g);
                    clipTorso();
                    c.stroke(l.silhouette,solid?patch:dark,2.3,lift*(solid?0.75:0.55));
                    c.fill(l.silhouette,fur,lift);
                }
                if(grab>0.001) {
                    Saved yarn(g);
                    c.translate(headX+f*8,min(97.,headY+32+2*sin(t*10)));
                    c.scale(grab,grab);
                    c.alpha=grab;
                    c.oval(0,0,10,10,gold);
                    c.rotate(sin(t*6)*0.55);
                    for(double d:{-3.,2.}) {
                        Path strand;
                        strand.move({-5+d,5}); strand.quad({-4+d,-3},{4+d,-6});
                        c.stroke(strand,orange,1.6);
                    }
                    c.alpha=1;
                }
            }
            {
                Saved headTransform(g);
                c.translate(headX,headY);
                c.rotate(-nap*0.13+talk*0.12+sway*0.045+p.bank*0.13+f*(stride.nod-0.055*run)+0.078*(p.right-p.left));
                c.scale(1-0.085*lookX*lookX,1-0.04*nap-0.04*run);
                body(skull.silhouette,fur);
                if(!outline) {
                    if(tuxedo) c.fill(skull.silhouette,dark,0.26*smooth(-0.26,-0.83,z)*(1-tuck));
                    face();
                }
            }
            if(!outline) {
                const double away=smooth(-0.26,-0.83,z);
                if(away>0.001) {
                    c.alpha=away; c.fill(torso,fur); markings(); c.alpha=1;
                }
                // Tuxedo white is already painted behind the head. It only
                // crosses the body when the cat curls up.
                const double tailFront=max(tuxedo?0.:away,smooth(0.67,0.94,tuck));
                if(tailFront>0.001) {
                    c.alpha=tailFront;
                    c.fill(tail.root,fur);
                    c.fill(tail.silhouette,fur);
                    c.fill(tail.cap,solid?fur:patch);
                    if(tuck>0.001) {
                        c.alpha=tuck*tuck;
                        c.fill(tail.root,dark);
                        c.fill(tail.silhouette,dark);
                        if(solid) c.fill(tail.cap,dark);
                        c.alpha=tailFront;
                    }
                    tailMarks();
                    c.alpha=1;
                }
            }
            // Roll the palm into view after the foot clears the shoulder.
            if(pawArt) for(int i=2;i<4;i++) {
                const Leg& l=legs[i];
                if(l.raised<=0.08) continue;
                const double sign=i==2?-1.:1.;
                const double lift=smooth(0.08,0.78,l.raised),show=smooth(0.40,0.86,l.raised);
                const double flex=sin(5.2*t+0.44*sign);
                const double angle=sign*(0.55*(1-show)-0.24*show+0.12*flex*show);
                auto atWrist=[&]() {
                    c.translate(l.foot.x,l.foot.y);
                    c.rotate(angle);
                    c.scale(sign*lift,lift*(0.68+0.32*show));
                };
                if(!outline && show*0.85>0.001) {
                    Saved cuff(g);
                    clipTorso(&l.silhouette);
                    atWrist();
                    c.stroke(pawArt->contour,solid?patch:dark,2.25,show*0.85);
                }
                Saved wrist(g);
                atWrist();
                body(pawArt->contour,tuxedo?white:fur);
                if(!outline && show>0.001) {
                    c.fill(pawArt->pad,pawPink,show);
                    for(const auto& toe:LiftedPaw::toes) {
                        Saved digit(g);
                        c.translate(toe.x,toe.y);
                        c.rotate(toe.angle);
                        c.oval(0,0,toe.rx,toe.ry,pawPink,show);
                    }
                }
            }
        }
    }
    if(p.meow>0.005) {
        Saved bubble(g);
        const double scale=(1+0.04*sin(13*t))*p.meow;
        c.translate(48,14); c.scale(scale,scale);
        c.alpha=p.meow;
        Path cloud(0,0,27,11),speech;
        c.fill(cloud,white); c.stroke(cloud,ink,2.1);
        speech.move({-10,9}); speech.line({-13,15}); speech.line({-2,10});
        c.fill(speech,ink);
        c.text(muted?L"...":L"MEOW!",0,4,11.4,ink);
        c.alpha=1;
    }
    if(nap>0.01) for(int i=0;i<3;i++) {
        const double v=std::fmod(t*0.45+i/3.,1.);
        c.alpha=nap*smooth(0,0.12,v)*smooth(1,0.78,v);
        if(c.alpha>0.001) c.text(L"z",52+17*v,46-29*v,11+6*v,0x8C8499);
        c.alpha=1;
    }
    if(sit>0.001) for(int i=0;i<3;i++) c.oval(28+i*10,15-3*sin(t*7-i*1.7),3.3,3.3,gold,sit);
    if(max(flop,shake)>0.001) for(double sign:{-1.,1.}) {
        const double x=52+sign*(25+3*wave),y=15+5*flop+sign*4*sin(10*t);
        Path star;
        star.move({x-6,y}); star.line({x-1,y-1}); star.line({x,y-8});
        star.line({x+2,y-1}); star.line({x+7,y}); star.line({x+2,y+2});
        star.line({x,y+7}); star.line({x-2,y+2}); star.close();
        c.fill(star,gold,max(flop,shake));
    }
    if(marker) {
        Path pointer;
        pointer.move({14,27}); pointer.line({23.4,32.3});
        pointer.line({19.2,34}); pointer.line({17.1,38.1}); pointer.close();
        c.stroke(pointer,white,5); c.stroke(pointer,ink,2.4); c.fill(pointer,gold);
    }
}
