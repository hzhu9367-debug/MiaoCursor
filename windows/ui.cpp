#include "ui.h"
#include "coats.h"
#include <commdlg.h>
#include <array>
using namespace Gdiplus;
namespace {
using std::wstring;
constexpr UINT ink=0x26252e, gray=0x696876, paper=0xf8f7f3, gold=0xf1b737;
const wchar_t* captions[]={L"待机",L"移动",L"左键",L"右键",L"中键",L"拖动",L"等待",L"滚动",L"音量",L"轻晃",L"晃晕",L"睡觉"};
Color rgb(UINT c,int alpha=255) { return Color(alpha,(c>>16)&255,(c>>8)&255,c&255); }
RectF rect(int id) {
    if(id>=firstAct && id<soundSwitch){
        int j=id-firstAct;
        return RectF(23.f+98*(j%6),354.f+94*(j/6),91,88);
    }
    if(id>=firstCat && id<sizeSlide) return RectF(262.f+88*(id-firstCat),120,80,111);
    switch(id) {
        case pauseCat: return RectF(502,17,104,40);
        case newCat: return RectF(516,76,90,31);
        case prevPage: return RectF(433,76,32,31);
        case nextPage: return RectF(470,76,32,31);
        case sizeSlide: return RectF(262,275,344,31);
        case soundSwitch: return RectF(19,558,191,35);
        case goldSwitch: return RectF(218,558,172,35);
        case quitButton: return RectF(519,558,88,35);
        default:return RectF();
    }
}
void box(Graphics& g,RectF r,float radius,UINT fill,UINT stroke=0,int alpha=255,float width=1.4f) {
    GraphicsPath p; float x=r.X,y=r.Y,d=radius*2,b=r.GetBottom(),e=r.GetRight();
    p.AddArc(x,y,d,d,180.f,90.f);p.AddArc(e-d,y,d,d,270.f,90.f);
    p.AddArc(e-d,b-d,d,d,0.f,90.f);p.AddArc(x,b-d,d,d,90.f,90.f);p.CloseFigure();
    if(alpha) {SolidBrush brush(rgb(fill,alpha));g.FillPath(&brush,&p);}
    if(stroke) { Pen pen(rgb(stroke),width);g.DrawPath(&pen,&p); }
}
void text(Graphics& g,const wstring& s,RectF r,float size,UINT c,bool bold=false,StringAlignment align=StringAlignmentNear) {
    // Use a native Chinese face when possible. Implicit per-character
    // substitution can give different metrics for mixed Chinese and Latin.
    static const wchar_t* name=[]() -> const wchar_t* {
        for(auto candidate:{L"Microsoft YaHei UI",L"Microsoft YaHei",L"Noto Sans CJK SC",L"PingFang SC",L"Heiti SC",L"SimHei",L"SimSun"}){
            FontFamily check(candidate);
            if(check.IsAvailable())return candidate;
        }
        return L"Segoe UI";
    }();
    FontFamily family(name);
    const FontFamily* face=family.IsAvailable()?&family:FontFamily::GenericSansSerif();
    Font font(face,size,bold?FontStyleBold:FontStyleRegular,UnitPixel);
    StringFormat f;f.SetAlignment(align);f.SetLineAlignment(StringAlignmentCenter);
    f.SetFormatFlags(StringFormatFlagsNoWrap);f.SetTrimming(StringTrimmingEllipsisCharacter);
    SolidBrush brush(rgb(c));
    g.DrawString(s.c_str(),(int)s.size(),&font,r,&f,&brush);
}
void dot(Graphics& g,float x,float y,float radius,UINT c,int alpha=255) {
    SolidBrush b(rgb(c,alpha)); g.FillEllipse(&b,x-radius,y-radius,radius*2,radius*2);
}
void cat(Graphics& g,const Coat& coat,CatPose p,float midX,float midY,float w,bool muted=false) {
    GraphicsState st=g.Save();g.TranslateTransform(midX-w/2,midY-w/2);
    g.ScaleTransform(w/112,w/112);
    drawCat(g,coat,p,false,muted);
    g.Restore(st);
}
CatPose still(int i) {
    CatPose p; p.time=.09;p.tailPhase=p.time*2.6;p.gait=15*p.time;
    switch((Action)i) {
        case Action::move:p.step=1;p.face=-.77;p.body=p.tail=p.tipYaw=-1.32;p.stream=.18;break;
        case Action::left:p.left=1;break;
        case Action::right:p.right=1;break;
        case Action::middle:p.left=p.right=1;break;
        case Action::drag:p.drag=1;p.stream=.76;break;
        case Action::load:p.sit=1;break;
        case Action::scroll:p.curl=1;p.roll=-p.time*10;break;
        case Action::volume:p.meow=1;break;
        case Action::shake:p.shake=1;break;
        case Action::dizzy:p.dizzy=1;break;
        case Action::sleep:p.sleep=1;break;
        default:break;
    }
    return p;
}
void preview(Graphics& g,const View& v) {
    const auto& coat=v.cats[v.selection];
    box(g,RectF(22,76,218,230),21,coat.background);
    for(int y=0;y<12;y++) for(int x=0;x<11;x++) dot(g,41.f+18*x,92.f+18*y,1.13,0xffffff,108);
    auto air=Stride(v.pose).airborne;
    SolidBrush shadow(rgb(ink,24-int(air*10)));float rad=64.f-float(air)*13;
    g.FillEllipse(&shadow,131.f-rad,231.f,rad*2,13.f);
    cat(g,coat,v.pose,131,182,169,v.muted);
    box(g,RectF(57,259,148,31),15,0xffffff,0,223);
    wstring state=v.demo>=0?captions[v.demo]:(v.paused?L"已暂停":captions[(int)v.live]);
    text(g,coat.name+L"  ·  "+state,RectF(61,258,140,32),14,ink,true,StringAlignmentCenter);
}
unsigned tint(unsigned c,double factor,unsigned target) {
    unsigned out=0;
    for(int i=0;i<24;i+=8) out|=unsigned(mix((c>>i)&255,(target>>i)&255,factor))<<i;
    return out;
}
UINT swapRGB(UINT c) {return ((c&255)<<16)|(c&0xff00)|((c>>16)&255);}
INT_PTR CALLBACK coatProc(HWND w,UINT msg,WPARAM wp,LPARAM lp) {
    auto* item=reinterpret_cast<Coat*>(GetWindowLongPtr(w,DWLP_USER));
    if(msg==WM_INITDIALOG) {
        item=reinterpret_cast<Coat*>(lp);SetWindowLongPtr(w,DWLP_USER,lp);
        SendDlgItemMessage(w,210,EM_SETLIMITTEXT,8,0);
        SetDlgItemText(w,210,item->name.c_str());
        for(auto label:{L"纯色",L"虎斑",L"三花",L"白袜"})
            SendDlgItemMessage(w,211,CB_ADDSTRING,0,(LPARAM)label);
        SendDlgItemMessage(w,211,CB_SETCURSEL,(int)item->pattern,0);
        return TRUE;
    }
    if(!item) return FALSE;
    if(msg==WM_DRAWITEM && wp==213) {
        auto* di=(DRAWITEMSTRUCT*)lp; HBRUSH b=CreateSolidBrush(swapRGB(item->coat));
        FillRect(di->hDC,&di->rcItem,b);DeleteObject(b);return TRUE;
    }
    if(msg==WM_COMMAND) {
        if(LOWORD(wp)==212) {
            static COLORREF custom[16]={};
            CHOOSECOLOR pick{};pick.lStructSize=sizeof pick;pick.hwndOwner=w;
            pick.lpCustColors=custom;pick.rgbResult=swapRGB(item->coat);
            pick.Flags=CC_FULLOPEN|CC_RGBINIT;
            if(ChooseColor(&pick)) {item->coat=swapRGB(pick.rgbResult);InvalidateRect(GetDlgItem(w,213),nullptr,FALSE);}
            return TRUE;
        }
        if(LOWORD(wp)==IDOK) {
            wchar_t name[10]{};GetDlgItemText(w,210,name,10);
            if(wstring(name).find_first_not_of(L" \t")==wstring::npos) {SetFocus(GetDlgItem(w,210));return TRUE;}
            int i=(int)SendDlgItemMessage(w,211,CB_GETCURSEL,0,0);
            unsigned base=item->coat;*item=builtins[std::clamp(i,0,3)];
            item->name=name;item->coat=base;item->shadow=tint(base,.22,0x231727);
            item->background=tint(base,.76,0xffefcf);
            if(i==1) item->mark=tint(base,.4,0x1e1017);
            EndDialog(w,IDOK);return TRUE;
        }
        if(LOWORD(wp)==IDCANCEL){ EndDialog(w,IDCANCEL);return TRUE; }
    }
    return FALSE;
}
} // namespace

bool chooseNewCat(HWND owner,Coat& result) {
    result.name=L"我的猫咪";
    return DialogBoxParam(GetModuleHandle(nullptr),MAKEINTRESOURCE(201),owner,coatProc,(LPARAM)&result)==IDOK;
}
bool enabled(const View& v,int i) {
    if(i<0||i>=buttonCount) return false;
    if(i>=firstCat && i<sizeSlide) return v.page*4+i-firstCat<(int)v.cats.size();
    if(i==prevPage) return v.page>0;
    if(i==nextPage) return (v.page+1)*4<(int)v.cats.size();
    return true;
}
int hitTest(const View& v,float x,float y) {
    for(int i=0;i<buttonCount;i++) if(enabled(v,i)&&rect(i).Contains(x,y)) return i;
    return none;
}
void drawPanel(Graphics& g,const View& v,bool previewOnly) {
    g.SetPageUnit(UnitPixel);g.SetSmoothingMode(SmoothingModeAntiAlias);
    g.SetTextRenderingHint(TextRenderingHintAntiAliasGridFit);
    SolidBrush background(rgb(paper));
    if(previewOnly){g.FillRectangle(&background,19,73,225,237);preview(g,v);return;}
    g.FillRectangle(&background,0,0,panelW,panelH);
    dot(g,43,36,20,gold);
    dot(g,43,40,6.2f,ink);
    for(int i=0;i<4;i++) dot(g,33.6f+6.35f*i,(i==0||i==3)?34.f:29.f,2.6f,ink);
    text(g,L"喵光标",RectF(74,10,170,49),27,ink,true);
    if(v.hotkey) text(g,L"Ctrl + Alt + M",RectF(332,18,154,39),14,gray,false,StringAlignmentFar);
    auto hover=[&](int i){return v.hover==i;};
    auto r=rect(pauseCat);box(g,r,20,hover(pauseCat)?0x494753:ink);
    text(g,v.paused?L"启用光标":L"暂停",r,16,0xffffff,true,StringAlignmentCenter);
    preview(g,v);
    text(g,L"选择猫咪",RectF(260,72,145,40),18,ink,true);
    for(int j=newCat;j<=nextPage;j++) {
        if(!enabled(v,j)) continue;
        r=rect(j);box(g,r,15,hover(j)?0xefe6cf:0xffffff);
        text(g,j==newCat?L"+ 新猫咪":(j==prevPage?L"‹":L"›"),r,j==newCat?14.f:20.f,ink,true,StringAlignmentCenter);
    }
    for(int i=0;i<4;i++) {
        int j=firstCat+i,k=v.page*4+i;
        if(!enabled(v,j)) continue;
        r=rect(j);const auto& coat=v.cats[k];bool on=k==v.selection;
        box(g,r,14,on?0xfff1c8:0xffffff,on?ink:(hover(j)?gold:0xe6e3db),255,on?2.f:1.f);
        cat(g,coat,still(0),r.X+40,r.Y+43,67);
        text(g,coat.name,RectF(r.X+3,r.Y+75,74,30),14,ink,true,StringAlignmentCenter);
        if(on){dot(g,r.X+67,r.Y+13,8,ink);dot(g,r.X+67,r.Y+13,3,gold);}
    }
    text(g,L"光标大小",RectF(261,239,178,35),16,ink,true);
    text(g,std::to_wstring(v.size)+L" px",RectF(450,239,156,35),15,gray,false,StringAlignmentFar);
    float x=273+321.f*(v.size-36)/60;
    box(g,RectF(272,287,323,6),3,0xe5e0d7);
    if(x>=278) box(g,RectF(272,287,x-272,6),3,ink);
    dot(g,x,290,11.45f,hover(sizeSlide)?gold:0xcac6be);dot(g,x,290,10,0xffffff);
    text(g,L"试试动作",RectF(21,313,167,39),18,ink,true);
    text(g,v.paused?L"已暂停，仍可预览动作":L"关闭窗口后仍在任务栏通知区域运行",RectF(207,314,399,37),13,gray,false,StringAlignmentFar);
    for(int i=0;i<12;i++) {
        int j=i+firstAct;r=rect(j);
        if(i==v.demo||hover(j))box(g,r,14,i==v.demo?0xffedb2:0xffffff);
        cat(g,v.cats[v.selection],still(i),r.X+45,r.Y+31,60);
        text(g,captions[i],RectF(r.X,r.Y+57,r.Width,27),14,ink,true,StringAlignmentCenter);
    }
    Pen line(rgb(0xe2dfd8),1);g.DrawLine(&line,24,548,604,548);
    for(int j:{soundSwitch,goldSwitch}){
        bool on=j==soundSwitch?v.sound:v.golden;
        r=rect(j);
        box(g,RectF(r.X+3,r.Y+7,41,22),11,on?ink:0xc9c6bf);
        dot(g,r.X+14+(on?19:0),r.Y+18,8.3f,0xffffff);
        text(g,j==soundSwitch?L"调音量时喵叫":L"金色箭头",RectF(r.X+51,r.Y,r.Width-50,35),14,ink,true);
    }
    r=rect(quitButton);if(hover(quitButton)) box(g,r,14,0xece9e2);
    text(g,L"退出应用",r,14,gray,true,StringAlignmentCenter);
    if(enabled(v,v.focus)) {r=rect(v.focus);r.Inflate(2,2);box(g,r,13,0,0xd69021,0,1.7f);}
}
