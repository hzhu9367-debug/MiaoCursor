#include "platform.h"
#include "motion.h"
#include <windowsx.h>
#include <cstdio>

namespace {
// Keep this class and the mutex stable across upgrades from 1.3.
constexpr wchar_t windowClass[]=L"MiaoCursor.Settings.1.3";
constexpr wchar_t overlayClass[]=L"MiaoCursor.Overlay.1.3";
constexpr wchar_t title[]=L"喵光标";
constexpr UINT trayEvent=WM_APP+1;
constexpr int trayId=19, hotId=39;
constexpr DWORD style=WS_OVERLAPPED|WS_CAPTION|WS_SYSMENU|WS_MINIMIZEBOX;
constexpr DWORD overlayStyle=WS_EX_LAYERED|WS_EX_TRANSPARENT|WS_EX_NOACTIVATE|WS_EX_TOOLWINDOW|WS_EX_TOPMOST;
constexpr int frameTimer=1, volumeTimer=2;
HINSTANCE module;
UINT shellRestart;
HICON appIcon;

int buttons(){
    return ((GetAsyncKeyState(VK_LBUTTON)&0x8000)?1:0) |
           ((GetAsyncKeyState(VK_RBUTTON)&0x8000)?2:0) |
           ((GetAsyncKeyState(VK_MBUTTON)&0x8000)?4:0);
}
Point toPoint(POINT p){return {double(p.x),double(p.y)};}
struct Placement {
    HMONITOR monitor=nullptr;
    RECT area{};
    double density=1;
    bool joinRight=false,joinBottom=false;
    void update(POINT p){
        auto current=MonitorFromPoint(p,MONITOR_DEFAULTTONEAREST);
        if(current!=monitor || !monitor) {
            monitor=current;MONITORINFO mi{};mi.cbSize=sizeof(mi);
            if(GetMonitorInfo(current,&mi))area=mi.rcMonitor;
            else area={0,0,GetSystemMetrics(SM_CXSCREEN),GetSystemMetrics(SM_CYSCREEN)};
            UINT x=96,y=96;
            if(SUCCEEDED(GetDpiForMonitor(current,MDT_EFFECTIVE_DPI,&x,&y)))density=std::clamp(x/96.,0.75,5.);
        }
        joinRight=MonitorFromPoint(POINT{area.right,p.y},MONITOR_DEFAULTTONULL)!=nullptr;
        joinBottom=MonitorFromPoint(POINT{p.x,area.bottom},MONITOR_DEFAULTTONULL)!=nullptr;
    }
    POINT origin(POINT p,int span,bool golden) const {
        double x=joinRight?0:smooth(1.32,0.02,double(area.right-p.x)/span);
        double y=joinBottom?0:smooth(1.26,0.02,double(area.bottom-p.y)/span);
        double gap=(golden?1:11)*density;
        return {p.x+std::lround(gap*(1-2*x)-mix(14,98,x)*span/112),
                p.y+std::lround(gap*(1-2*y)-mix(27,97,y)*span/112)};
    }
};
struct App {
    HWND win=nullptr,overlay=nullptr;
    Surface board,pet;
    View v;
    CatRig rig,preview;
    CatMotion motion;
    GoldenPointer arrow;
    Volume volume;
    Placement location;
    double lastTime=0,lastFrame=0,lastPanel=0,scroll=0,start=0,lastMeow=-100;
    POINT last{},lastRaw{};
    bool hasLast=false,slider=false,inTray=false,dirty=true,tracking=false;
    bool overlayShown=false,timing=false,test=false,shutting=false,raw=false;
    int interval=0,pixels=0,draws=0;
    float scale=1;
    void invalidate(){ dirty=true; if(IsWindowVisible(win)) InvalidateRect(win,nullptr,FALSE); }
    void show(){
        ShowWindow(win,IsIconic(win)?SW_RESTORE:SW_SHOW);
        SetForegroundWindow(win);invalidate();
    }
    void installTray() {
        NOTIFYICONDATA n{};n.cbSize=sizeof n;n.hWnd=win;n.uID=trayId;
        n.uFlags=NIF_ICON|NIF_MESSAGE|NIF_TIP;n.uCallbackMessage=trayEvent;n.hIcon=appIcon;
        lstrcpyn(n.szTip,v.paused?L"喵光标 · 已暂停":L"喵光标 · 右键打开菜单",128);
        if(Shell_NotifyIcon(inTray?NIM_MODIFY:NIM_ADD,&n))inTray=true;
    }
    void removeTray(){
        if(!inTray)return;
        NOTIFYICONDATA n{};n.cbSize=sizeof n;n.hWnd=win;n.uID=trayId;
        Shell_NotifyIcon(NIM_DELETE,&n);inTray=false;
    }
    void sampleMouse(bool on) {
        RAWINPUTDEVICE d{1,2,on?DWORD(RIDEV_INPUTSINK):DWORD(RIDEV_REMOVE),on?win:nullptr};
        if(on||raw) raw=RegisterRawInputDevices(&d,1,sizeof d)!=FALSE && on;
    }
    void tickEvery(int ms){
        if(interval==ms)return;
        if(ms)SetTimer(win,frameTimer,ms,nullptr);else KillTimer(win,frameTimer);
        interval=ms;
        if(ms>0&&ms<20&&!timing)timing=timeBeginPeriod(1)==TIMERR_NOERROR;
        else if((ms>=20||ms==0)&&timing){timeEndPeriod(1);timing=false;}
    }
    void hideOverlay(){
        if(overlayShown){ShowWindow(overlay,SW_HIDE);overlayShown=false;}
    }
    void stop() {
        tickEvery(0);KillTimer(win,volumeTimer);
        sampleMouse(false);volume.stop();hideOverlay();arrow.restore();
        PlaySound(nullptr,nullptr,0);
        lastTime=0;scroll=0;motion.reset();hasLast=false;
    }
    void resume(){
        if(shutting||v.paused)return;
        if(v.golden&&!arrow.apply())v.golden=false;
        sampleMouse(true);tickEvery(16);
        SetTimer(win,volumeTimer,4000,nullptr);
        if(!test)volume.refresh(win);
        frame();
    }
    void pause(){
        v.paused=!v.paused;
        if(v.paused){stop();v.live=Action::idle;v.pose=CatPose{};v.demo=-1;}
        else resume();
        installTray();invalidate();
    }
    void setSize(int size){
        v.size=std::clamp(size,36,96);invalidate();
    }
    void select(int index) {
        if(index<0||index>=(int)v.cats.size())return;
        v.selection=index;v.page=index/4;putDword(L"Current",index);invalidate();
    }
    void play(){
        if(!v.sound||seconds()-lastMeow<.48)return;
        lastMeow=seconds();PlaySound(MAKEINTRESOURCE(102),module,SND_RESOURCE|SND_ASYNC|SND_NODEFAULT);
    }
    void activate(int id) {
        if(!enabled(v,id))return;
        if(id==pauseCat){pause();return;}
        if(id==newCat) {
            if(v.cats.size()>=256){MessageBox(win,L"猫咪已达保存上限。",title,MB_OK);return;}
            Coat item=v.cats[v.selection];
            if(chooseNewCat(win,item)) {
                if(!saveCoat((int)v.cats.size(),item))MessageBox(win,L"当前用户的设置无法写入。",title,MB_ICONWARNING);
                else {v.cats.push_back(item);select((int)v.cats.size()-1);}
            }
        } else if(id==prevPage||id==nextPage) v.page+=id==prevPage?-1:1;
        else if(id>=firstCat&&id<sizeSlide) select(v.page*4+id-firstCat);
        else if(id>=firstAct&&id<soundSwitch) {
            v.demo=id-firstAct;start=seconds();tickEvery(16);
            if(v.demo==(int)Action::volume)play();
        } else if(id==soundSwitch) {
            v.sound=!v.sound;putDword(L"Sound",v.sound);
            if(!v.sound)PlaySound(nullptr,nullptr,0);
        } else if(id==goldSwitch) {
            if(v.golden){arrow.restore();v.golden=false;}
            else if(MessageBox(win,L"将临时把 Windows 的普通箭头换成金色小箭头。\n暂停或退出时恢复，文字和缩放指针不变。\n\n本次运行要使用金色箭头吗？",
                         title,MB_OKCANCEL|MB_ICONINFORMATION)==IDOK){
                v.golden=v.paused||arrow.apply();
                if(!v.golden)MessageBox(win,L"这台电脑暂时无法切换，已保留系统箭头。",title,MB_OK);
            }
        } else if(id==quitButton){DestroyWindow(win);return;}
        invalidate();
    }
    void trayMenu(){
        HMENU m=CreatePopupMenu();
        AppendMenu(m,MF_STRING,1,L"打开喵光标");
        AppendMenu(m,MF_STRING,2,v.paused?L"继续使用":L"暂停");
        AppendMenu(m,MF_SEPARATOR,0,nullptr);
        for(int i=0;i<std::min(8,(int)v.cats.size());i++){
            AppendMenu(m,MF_STRING|(v.selection==i?MF_CHECKED:0),100+i,v.cats[i].name.c_str());
        }
        AppendMenu(m,MF_SEPARATOR,0,nullptr);
        AppendMenu(m,MF_STRING|(v.sound?MF_CHECKED:0),3,L"调音量时喵叫");
        AppendMenu(m,MF_STRING,4,L"退出喵光标");
        POINT p{};GetCursorPos(&p);SetForegroundWindow(win);
        int id=TrackPopupMenu(m,TPM_RETURNCMD|TPM_RIGHTBUTTON,p.x,p.y,0,win,nullptr);
        PostMessage(win,WM_NULL,0,0);DestroyMenu(m);
        if(id==1)show();else if(id==2)pause();else if(id==3)activate(soundSwitch);
        else if(id==4)DestroyWindow(win);else if(id>=100)select(id-100);
    }
    void paint(){
        PAINTSTRUCT ps{};HDC dc=BeginPaint(win,&ps);RECT rc{};GetClientRect(win,&rc);
        bool partial=!dirty&&board.w==rc.right&&board.h==rc.bottom;
        if(board.resize(rc.right,rc.bottom)){
            {
                Gdiplus::Graphics g(board.image.get());
                g.ScaleTransform(float(rc.right)/panelW,float(rc.bottom)/panelH);
                drawPanel(g,v,partial);
            }
            dirty=false;
            BitBlt(dc,0,0,rc.right,rc.bottom,board.dc,0,0,SRCCOPY);
        }
        EndPaint(win,&ps);
    }
    // This is the same monotonic pose update as the real pointer, fed a
    // repeatable motion for a clicked preview. It never moves the mouse.
    void updatePreview(double now,Point velocity,double wheel){
        if(!IsWindowVisible(win)||IsIconic(win))return;
        if(v.demo<0&&!v.paused) {v.pose=livePose;v.muted=volume.quiet;}
        else {
            auto action=v.demo<0?Action::idle:Action(v.demo);
            double u=now-start;
            double dt=std::clamp(now-lastPanel,0.,0.05);
            velocity={};wheel=0;
            if(u>=(action==Action::move?4.:2.6)){
                v.demo=-1;action=Action::idle;invalidate();
            }
            if(action==Action::move || action==Action::drag){
                const double yaw=-1.44+2.95*smooth(1.5,2.15,u);
                double speed=(215+1000*smooth(.35,.78,u))*(1-smooth(3.08,3.27,u));
                if(action==Action::drag)speed*=0.34;
                velocity={sin(yaw)*speed,cos(yaw)*speed};
                if(u>=3.27)action=Action::idle;
            }
            if(action==Action::scroll)wheel=dt*9;
            if(action>=Action::left&&action<=Action::middle&&std::fmod(u,.9)>=.22)action=Action::idle;
            if((action==Action::shake||action==Action::volume||action==Action::dizzy||action==Action::drag)
               &&std::fmod(u,1.3)>=.9)action=Action::idle;
            v.pose=preview.sample(action,now,velocity,wheel);v.muted=false;
        }
        lastPanel=now;
        RECT r{LONG(18*scale),LONG(72*scale),LONG(245*scale),LONG(311*scale)};
        InvalidateRect(win,&r,FALSE);
    }
    CatPose livePose;
    void frame() {
        if(shutting)return;
        double now=seconds(),dt=now-lastTime;
        if(v.paused){
            if(v.demo>=0)updatePreview(now,{},0);
            if(v.demo<0)tickEvery(0);
            return;
        }
        CURSORINFO mouse{};mouse.cbSize=sizeof mouse;
        if(!GetCursorInfo(&mouse)||!(mouse.flags&CURSOR_SHOWING)){
            hideOverlay();hasLast=false;
            if(v.demo>=0)updatePreview(now,{},0);
            tickEvery(v.demo>=0?16:48);return;
        }
        POINT p=mouse.ptScreenPos;
        location.update(p);
        double wheel=scroll;scroll=0;
        auto a=motion.update(now,toPoint(p),buttons(),false);
        v.live=a;
        Point velocity{};
        if(hasLast && dt>.001 && dt<.3) {
            double dx=(p.x-last.x)/location.density,dy=(p.y-last.y)/location.density;
            if(std::hypot(dx,dy)<300)velocity={dx/std::min(dt,.04),dy/std::min(dt,.04)};
        }
        last=p;hasLast=true;lastTime=now;
        livePose=rig.sample(a,now,velocity,wheel);
        pixels=(int)std::lround(v.size*location.density);
        if(pet.resize(pixels,pixels)){
            pet.paintCat(v.cats[v.selection],livePose,volume.quiet);
            if(pet.put(overlay,location.origin(p,pixels,v.golden))){
                if(!overlayShown){ShowWindow(overlay,SW_SHOWNOACTIVATE);overlayShown=true;}
                draws++;
            }else hideOverlay();
        }
        updatePreview(now,velocity,wheel);
        tickEvery(livePose.settled && v.demo<0?(a==Action::sleep?100:48):16);
    }
    void input(HRAWINPUT input) {
        if(v.paused||shutting)return;
        RAWINPUT packet{};UINT bytes=sizeof packet;
        if(GetRawInputData(input,RID_INPUT,&packet,&bytes,sizeof(RAWINPUTHEADER))==UINT(-1)
           || packet.header.dwType!=RIM_TYPEMOUSE)return;
        auto& e=packet.data.mouse;
        bool wheel=(e.usButtonFlags&(RI_MOUSE_WHEEL|RI_MOUSE_HWHEEL))!=0;
        if(wheel)scroll+=short(e.usButtonData)*.25/WHEEL_DELTA;
        POINT p{};if(!GetCursorPos(&p))return;
        if(!e.usButtonFlags && p.x==lastRaw.x && p.y==lastRaw.y)return;
        lastRaw=p;
        double now=seconds();
        motion.update(now,toPoint(p),buttons(),wheel);
        if(interval>16)tickEvery(16);
        // A faster input stream can advance the overlay without redrawing
        // the whole cat. Keep the hotspot owned by Windows in both modes.
        if(overlayShown && pixels>0 && now-lastFrame>.003) {
            lastFrame=now;
            if(MonitorFromPoint(p,MONITOR_DEFAULTTONEAREST)!=location.monitor)location.update(p);
            auto origin=location.origin(p,pixels,v.golden);
            SetWindowPos(overlay,nullptr,origin.x,origin.y,0,0,SWP_NOACTIVATE|SWP_NOSIZE|SWP_NOZORDER|SWP_NOSENDCHANGING);
        }
    }
};
LRESULT CALLBACK overlayProc(HWND w,UINT msg,WPARAM wp,LPARAM lp) {
    if(msg==WM_NCHITTEST)return HTTRANSPARENT;
    if(msg==WM_MOUSEACTIVATE)return MA_NOACTIVATE;
    if(msg==WM_ERASEBKGND)return 1;
    return DefWindowProc(w,msg,wp,lp);
}
LRESULT CALLBACK proc(HWND w,UINT msg,WPARAM wp,LPARAM lp) {
    auto* a=(App*)GetWindowLongPtr(w,GWLP_USERDATA);
    if(msg==WM_NCCREATE){
        a=(App*)((CREATESTRUCT*)lp)->lpCreateParams;
        a->win=w;SetWindowLongPtr(w,GWLP_USERDATA,(LONG_PTR)a);
    }
    if(!a)return DefWindowProc(w,msg,wp,lp);
    auto& v=a->v;
    auto x=[&]{return GET_X_LPARAM(lp)/a->scale;};
    auto y=[&]{return GET_Y_LPARAM(lp)/a->scale;};
    auto dragSize=[&]{a->setSize(36+(int)std::lround((x()-273)*60./321));};
    if(msg==shellRestart && shellRestart){a->inTray=false;a->installTray();if(!a->inTray)a->show();return 0;}
    switch(msg) {
    case WM_ERASEBKGND:return 1;
    case WM_PAINT:a->paint();return 0;
    case WM_SIZE:
        if(wp!=SIZE_MINIMIZED && LOWORD(lp)>0)a->scale=float(LOWORD(lp))/panelW;
        a->dirty=true;return 0;
    case WM_DPICHANGED: {
        auto r=(RECT*)lp;
        SetWindowPos(w,nullptr,r->left,r->top,r->right-r->left,r->bottom-r->top,SWP_NOZORDER|SWP_NOACTIVATE);
        a->location.monitor=nullptr;a->invalidate();return 0;
    }
    case WM_DISPLAYCHANGE:case WM_SETTINGCHANGE:a->location.monitor=nullptr;break;
    case WM_INPUT:
        a->input((HRAWINPUT)lp);break;
    case WM_TIMER:
        if(wp==frameTimer)a->frame();
        if(wp==volumeTimer&&!v.paused&&!a->test)a->volume.refresh(w);
        return 0;
    case volumeMessage: {
        bool quiet=wp!=0||lp<=0;
        if(!v.paused && a->volume.level>=0 && (lp!=a->volume.level||a->volume.quiet!=quiet)){
            a->volume.level=(int)lp;a->volume.quiet=quiet;
            a->motion.volumeChanged(seconds());a->tickEvery(16);
            if(quiet)PlaySound(nullptr,nullptr,0);else a->play();
        }
        return 0;
    }
    case WM_HOTKEY: if(wp==hotId)a->pause();return 0;
    case trayEvent:
        if(lp==WM_LBUTTONUP||lp==NIN_SELECT||lp==NIN_KEYSELECT)a->show();
        if(lp==WM_RBUTTONUP||lp==WM_CONTEXTMENU)a->trayMenu();
        return 0;
    case WM_MOUSEMOVE: {
        if(!a->tracking) {
            TRACKMOUSEEVENT t{sizeof t,TME_LEAVE,w,0};a->tracking=TrackMouseEvent(&t)!=0;
        }
        if(a->slider){dragSize();return 0;}
        int hover=hitTest(v,x(),y());
        if(hover!=v.hover){v.hover=hover;a->invalidate();}
        return 0;
    }
    case WM_MOUSELEAVE:v.hover=none;a->tracking=false;a->invalidate();return 0;
    case WM_SETCURSOR:
        if(LOWORD(lp)==HTCLIENT) {
            SetCursor(LoadCursor(nullptr,v.hover!=none?IDC_HAND:IDC_ARROW));return TRUE;
        }
        break;
    case WM_LBUTTONDOWN: {
        int hit=hitTest(v,x(),y());v.focus=none;
        if(hit==sizeSlide){SetCapture(w);a->slider=true;dragSize();}
        else if(hit==none&&y()<68)SendMessage(w,WM_NCLBUTTONDOWN,HTCAPTION,0);
        else a->activate(hit);
        return 0;
    }
    case WM_CAPTURECHANGED:case WM_LBUTTONUP:
        if(a->slider){a->slider=false;putDword(L"Size",v.size);if(GetCapture()==w)ReleaseCapture();}
        return 0;
    case WM_MOUSEWHEEL:
        if(v.hover==sizeSlide){a->setSize(v.size+(GET_WHEEL_DELTA_WPARAM(wp)>0?2:-2));putDword(L"Size",v.size);}
        return 0;
    case WM_KEYDOWN:
        if(wp==VK_ESCAPE)SendMessage(w,WM_CLOSE,0,0);
        if(wp==VK_TAB) {
            int step=GetKeyState(VK_SHIFT)<0?-1:1;
            if(v.focus==none&&step<0)v.focus=0;
            do{ v.focus=(v.focus+step+buttonCount)%buttonCount; }while(!enabled(v,v.focus));
            a->invalidate();
        }
        if((wp==VK_SPACE||wp==VK_RETURN)&&!(lp&(1<<30)))a->activate(v.focus);
        if(v.focus==sizeSlide&&(wp==VK_LEFT||wp==VK_RIGHT)){a->setSize(v.size+(wp==VK_RIGHT?1:-1));putDword(L"Size",v.size);}
        return 0;
    case WM_POWERBROADCAST:
        if(wp==PBT_APMSUSPEND)a->stop();
        if(wp==PBT_APMRESUMEAUTOMATIC)a->resume();
        return TRUE;
    case WM_CLOSE:
        if(a->inTray){v.demo=-1;ShowWindow(w,SW_HIDE);if(v.paused)a->tickEvery(0);}
        else DestroyWindow(w);
        return 0;
    case WM_ENDSESSION:if(wp)a->stop();return 0;
    case WM_DESTROY:
        a->shutting=true;a->stop();a->removeTray();
        if(v.hotkey)UnregisterHotKey(w,hotId);
        if(a->overlay)DestroyWindow(a->overlay);
        PostQuitMessage(0);return 0;
    }
    return DefWindowProc(w,msg,wp,lp);
}

bool registerClasses() {
    WNDCLASSEX c{};c.cbSize=sizeof c;c.hInstance=module;c.lpfnWndProc=proc;c.lpszClassName=windowClass;
    c.hIcon=appIcon;c.hIconSm=appIcon;c.hCursor=LoadCursor(nullptr,IDC_ARROW);
    if(!RegisterClassEx(&c))return false;
    c.lpfnWndProc=overlayProc;c.lpszClassName=overlayClass;
    return RegisterClassEx(&c)!=0;
}

// Explicit test mode uses the same GDI+ drawing paths, creates a transparent
// window and exercises the tray lifecycle without changing the system cursor.
int smoke(App& a) {
    Surface shot;
    if(!shot.resize(panelW*2,panelH*2))return 11;
    a.v.hotkey=true;
    {
        Gdiplus::Graphics g(shot.image.get());g.ScaleTransform(2,2);drawPanel(g,a.v,false);
    }
    if(!shot.save(L"Windows-Preview.png"))return 12;
    if(!FindResource(module,MAKEINTRESOURCE(102),L"WAVE"))return 13;
    if(!FindResource(module,MAKEINTRESOURCE(103),RT_RCDATA))return 14;
    if(!a.pet.resize(116,116))return 15;
    CatRig testRig;bool visible=false;
    for(int i=0;i<120;i++) {
        auto p=testRig.sample(i<72?Action::move:Action::idle,i/60.,{i<72?-1230.:0.,0.});
        a.pet.paintCat(a.v.cats[i/30],p,false);
        if(i==59){
            auto bytes=(unsigned*)a.pet.data;
            int count=0;
            for(int j=0;j<116*116;j++)if((bytes[j]>>24)>64)count++;
            visible=count>1200&&count<11000;
        }
    }
    if(!visible)return 16;
    if(!a.pet.put(a.overlay,{10,10}))return 17;
    if(SendMessage(a.overlay,WM_NCHITTEST,0,MAKELPARAM(48,48))!=HTTRANSPARENT)return 18;
    if((GetWindowLongPtr(a.overlay,GWL_EXSTYLE)&overlayStyle)!=overlayStyle)return 19;
    a.installTray();
    bool tray=a.inTray;
    a.removeTray();
    std::printf("MiaoCursor 1.4.4: setup resources, GDI+ 120 frames, overlay, hit test passed. tray=%d\n",int(tray));
    return 0;
}
int run(bool test) {
    App a;a.test=test;
    if(test)a.v.cats.assign(std::begin(builtins),std::end(builtins));
    else loadPrefs(a.v);
    appIcon=LoadIcon(module,MAKEINTRESOURCE(101));
    shellRestart=RegisterWindowMessage(L"TaskbarCreated");
    if(!registerClasses())return 2;
    HDC dc=GetDC(nullptr);
    int dpi=GetDeviceCaps(dc,LOGPIXELSX);
    ReleaseDC(nullptr,dc);
    RECT desk{};SystemParametersInfo(SPI_GETWORKAREA,0,&desk,0);
    double factor=std::min({dpi/96.,(desk.bottom-desk.top-60.)/panelH,(desk.right-desk.left-30.)/panelW});
    factor=std::max(0.6,factor);
    RECT bounds={0,0,LONG(panelW*factor),LONG(panelH*factor)};
    AdjustWindowRectEx(&bounds,style,FALSE,0);
    int width=bounds.right-bounds.left,height=bounds.bottom-bounds.top;
    int left=(desk.left+desk.right-width)/2,top=(desk.top+desk.bottom-height)/2;
    HWND w=CreateWindowEx(0,windowClass,title,style,left,top,width,height,nullptr,nullptr,module,&a);
    if(!w)return 3;
    a.overlay=CreateWindowEx(overlayStyle,overlayClass,L"",WS_POPUP,0,0,96,96,nullptr,nullptr,module,nullptr);
    if(!a.overlay){DestroyWindow(w);return 4;}
    if(test){
        int result=smoke(a);DestroyWindow(w);return result;
    }
    a.v.hotkey=RegisterHotKey(w,hotId,MOD_CONTROL|MOD_ALT|MOD_NOREPEAT,'M')!=FALSE;
    a.installTray();a.show();a.resume();
    MSG msg{};
    while(GetMessage(&msg,nullptr,0,0)>0) {
        TranslateMessage(&msg);DispatchMessage(&msg);
    }
    if(!a.shutting)DestroyWindow(w);
    return 0;
}
} // namespace

int WINAPI wWinMain(HINSTANCE instance,HINSTANCE,PWSTR cmd,int) {
    module=instance;
    bool test=wcscmp(cmd,L"--smoke-test")==0;
    HANDLE mutex=CreateMutex(nullptr,FALSE,L"Local\\MiaoCursor.App.1.3");
    if(!mutex)return 1;
    if(GetLastError()==ERROR_ALREADY_EXISTS){
        HWND other=FindWindow(windowClass,nullptr);
        if(other&&!test){ ShowWindow(other,SW_RESTORE);SetForegroundWindow(other); }
        CloseHandle(mutex);return test?20:0;
    }
    HRESULT hr=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
    Gdiplus::GdiplusStartupInput input;ULONG_PTR gdip=0;
    int code=5;
    if(Gdiplus::GdiplusStartup(&gdip,&input,nullptr)==Gdiplus::Ok) {
        code=run(test);
        Gdiplus::GdiplusShutdown(gdip);
    }
    if(SUCCEEDED(hr))CoUninitialize();
    CloseHandle(mutex);
    if(code&&!test)MessageBox(nullptr,L"暂时无法创建猫咪窗口，请重新启动喵光标。",title,MB_ICONERROR);
    return code;
}
