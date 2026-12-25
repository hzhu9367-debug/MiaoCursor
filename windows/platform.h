#pragma once
#include "ui.h"
#include "coats.h"
#include <mmsystem.h>
#include <mmdeviceapi.h>
#include <endpointvolume.h>
#include <shellapi.h>
#include <shellscalingapi.h>
#include <memory>

inline double seconds() {
    static const double frequency=[] {LARGE_INTEGER n;QueryPerformanceFrequency(&n);return double(n.QuadPart);}();
    LARGE_INTEGER n;QueryPerformanceCounter(&n);return n.QuadPart/frequency;
}

// The non-activating overlay uses premultiplied BGRA. The same surface also
// backs the panel, with no bitmap allocation on the animation path.
struct Surface {
    HDC dc=nullptr;
    HBITMAP bitmap=nullptr;
    HGDIOBJ old=nullptr;
    void* data=nullptr;
    int w=0,h=0;
    std::unique_ptr<Gdiplus::Bitmap> image;
    Surface()=default;
    Surface(const Surface&)=delete;
    ~Surface(){ clear(); }
    void clear(){
        image.reset();
        if(dc && old) SelectObject(dc,old);
        if(bitmap) DeleteObject(bitmap);
        if(dc) DeleteDC(dc);
        dc=nullptr;old=nullptr;bitmap=nullptr;data=nullptr;
        w=h=0;
    }
    bool resize(int width,int height) {
        if(width==w && height==h && image) return true;
        clear();
        if(width<=0||height<=0||width>8192||height>8192)return false;
        BITMAPINFO bmi{};
        auto& f=bmi.bmiHeader;
        f.biSize=sizeof f;f.biWidth=width;f.biHeight=-height;
        f.biPlanes=1;f.biBitCount=32;f.biCompression=BI_RGB;
        dc=CreateCompatibleDC(nullptr);
        bitmap=CreateDIBSection(dc,&bmi,DIB_RGB_COLORS,&data,nullptr,0);
        if(!dc||!bitmap||!data){clear();return false;}
        old=SelectObject(dc,bitmap); w=width;h=height;
        image=std::make_unique<Gdiplus::Bitmap>(w,h,w*4,PixelFormat32bppPARGB,(BYTE*)data);
        if(image->GetLastStatus()!=Gdiplus::Ok){clear();return false;}
        return true;
    }
    void paintCat(const Coat& cat,const CatPose& pose,bool muted) {
        Gdiplus::Graphics g(image.get());
        g.Clear(Gdiplus::Color(0,0,0,0));
        g.SetPageUnit(Gdiplus::UnitPixel);
        g.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);
        g.ScaleTransform(w/112.f,h/112.f);
        drawCat(g,cat,pose,false,muted);
    }
    bool put(HWND window,POINT dst) {
        POINT src{};SIZE size{w,h};BLENDFUNCTION blend{AC_SRC_OVER,0,255,AC_SRC_ALPHA};
        return UpdateLayeredWindow(window,nullptr,&dst,&size,dc,&src,0,&blend,ULW_ALPHA)!=0;
    }
    bool save(const wchar_t* path) {
        const CLSID png={0x557cf406,0x1a04,0x11d3,{0x9a,0x73,0x00,0x00,0xf8,0x1e,0xf3,0x2e}};
        return image && image->Save(path,&png,nullptr)==Gdiplus::Ok;
    }
};

inline constexpr wchar_t prefsKey[]=L"Software\\MiaoCursor";
inline void putDword(const wchar_t* key,DWORD value) {
    RegSetKeyValue(HKEY_CURRENT_USER,prefsKey,key,REG_DWORD,&value,sizeof value);
}
inline DWORD getDword(const wchar_t* key,DWORD fallback) {
    DWORD n=sizeof(DWORD),value=0;
    return RegGetValue(HKEY_CURRENT_USER,prefsKey,key,RRF_RT_REG_DWORD,nullptr,&value,&n)==ERROR_SUCCESS?value:fallback;
}
inline void loadPrefs(View& v) {
    v.cats.assign(std::begin(builtins),std::end(builtins));
    v.size=std::clamp<DWORD>(getDword(L"Size",58),36,96);
    v.sound=getDword(L"Sound",1)!=0;
    for(DWORD i=4;i<256;i++) {
        auto key=L"Coat"+std::to_wstring(i);
        wchar_t name[10]={};DWORD size=sizeof name;
        if(RegGetValue(HKEY_CURRENT_USER,prefsKey,key.c_str(),RRF_RT_REG_SZ,nullptr,name,&size)!=ERROR_SUCCESS)break;
        Coat c;
        UINT* fields[]={&c.coat,&c.shadow,&c.mark,&c.eyes,&c.nose,&c.ear,&c.background};
        for(int k=0;k<7;k++) *fields[k]=getDword((key+L"."+std::to_wstring(k)).c_str(),*fields[k])&0xffffff;
        c.pattern=(Pattern)std::min<DWORD>(3,getDword((key+L".type").c_str(),0));
        c.name=name;v.cats.push_back(c);
    }
    v.selection=std::min<DWORD>(getDword(L"Current",0),DWORD(v.cats.size()-1));
    v.page=v.selection/4;
}
inline bool saveCoat(int index,const Coat& coat) {
    auto key=L"Coat"+std::to_wstring(index);
    unsigned fields[]={coat.coat,coat.shadow,coat.mark,coat.eyes,coat.nose,coat.ear,coat.background};
    for(int k=0;k<7;k++) putDword((key+L"."+std::to_wstring(k)).c_str(),fields[k]);
    putDword((key+L".type").c_str(),(DWORD)coat.pattern);
    return RegSetKeyValue(HKEY_CURRENT_USER,prefsKey,key.c_str(),REG_SZ,coat.name.c_str(),DWORD((coat.name.size()+1)*2))==ERROR_SUCCESS;
}

// Optional only. Keep the actual Windows pointer visible and clickable.
// Only the normal arrow is temporarily changed, never the I-beam, resizing
// cursors or the user's saved scheme.
class GoldenPointer {
    HCURSOR backup=nullptr;
public:
    ~GoldenPointer() { restore(); }
    bool restore() {
        if(!backup) return true;
        auto original=backup;backup=nullptr;
        if(SetSystemCursor(original,32512))return true;
        DestroyCursor(original);
        return SystemParametersInfo(SPI_SETCURSORS,0,nullptr,0)!=0;
    }
    bool apply() {
        if(backup)return true;
        int n=std::clamp(GetSystemMetrics(SM_CXCURSOR),24,128);
        Surface arrow;
        if(!arrow.resize(n,n))return false;
        {
            using namespace Gdiplus;
            Graphics g(arrow.image.get());g.Clear(Color(0,0,0,0));g.SetSmoothingMode(SmoothingModeAntiAlias);
            g.ScaleTransform(n/32.f,n/32.f);
            PointF p[]={{3,3},{18,11},{11,13},{8,20}};
            Pen border(Color(255,255,255),5.f),edge(Color(31,29,41),2.4f);
            border.SetLineJoin(LineJoinRound);edge.SetLineJoin(LineJoinRound);
            SolidBrush yellow(Color(255,197,57));
            g.DrawPolygon(&border,p,4);g.FillPolygon(&yellow,p,4);g.DrawPolygon(&edge,p,4);
        }
        HBITMAP mask=CreateBitmap(n,n,1,1,nullptr);
        if(!mask)return false;
        SelectObject(arrow.dc,arrow.old);
        ICONINFO info{};info.xHotspot=info.yHotspot=DWORD(3*n/32);info.hbmMask=mask;info.hbmColor=arrow.bitmap;
        HCURSOR cursor=CreateIconIndirect(&info);DeleteObject(mask);
        if(!cursor)return false;
        auto saved=CopyCursor(LoadCursor(nullptr,IDC_ARROW));
        if(!saved||!SetSystemCursor(cursor,32512)){
            if(saved)DestroyCursor(saved);
            DestroyCursor(cursor);return false;
        }
        backup=saved;return true;
    }
};

// Listen only for output volume notifications. No microphone or audio
// capture. Reconnect if the default output device changes.
constexpr UINT volumeMessage=WM_APP+7;
class VolumeEvents final: public IAudioEndpointVolumeCallback {
    LONG refs=1;
    const HWND window;
public:
    explicit VolumeEvents(HWND w):window(w){}
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid,void** out) override {
        if(!out)return E_POINTER;
        *out=nullptr;
        if(iid!=__uuidof(IUnknown) && iid!=__uuidof(IAudioEndpointVolumeCallback))return E_NOINTERFACE;
        *out=static_cast<IAudioEndpointVolumeCallback*>(this);AddRef();return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return InterlockedIncrement(&refs); }
    ULONG STDMETHODCALLTYPE Release() override {LONG n=InterlockedDecrement(&refs);if(!n)delete this;return n;}
    HRESULT STDMETHODCALLTYPE OnNotify(PAUDIO_VOLUME_NOTIFICATION_DATA e) override {
        if(e)PostMessage(window,volumeMessage,e->bMuted,(LPARAM)std::lround(e->fMasterVolume*10000));
        return S_OK;
    }
};
class Volume {
    IAudioEndpointVolume* endpoint=nullptr;
    VolumeEvents* events=nullptr;
    std::wstring active;
public:
    int level=-1; bool quiet=false;
    ~Volume(){stop();}
    void stop(){
        if(endpoint && events)endpoint->UnregisterControlChangeNotify(events);
        if(events)events->Release();
        if(endpoint)endpoint->Release();
        events=nullptr;endpoint=nullptr;active.clear();level=-1;
    }
    void refresh(HWND w) {
        IMMDeviceEnumerator* en=nullptr;
        if(FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator),nullptr,CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&en))))return;
        IMMDevice* dev=nullptr;
        HRESULT hr=en->GetDefaultAudioEndpoint(eRender,eMultimedia,&dev);en->Release();
        if(FAILED(hr)||!dev){stop();return;}
        LPWSTR id=nullptr;
        if(SUCCEEDED(dev->GetId(&id)) && id && active!=id) {
            stop();
            if(SUCCEEDED(dev->Activate(__uuidof(IAudioEndpointVolume),CLSCTX_ALL,nullptr,(void**)&endpoint)) && endpoint) {
                events=new VolumeEvents(w);
                float f=0;BOOL mute=FALSE;
                endpoint->GetMasterVolumeLevelScalar(&f);endpoint->GetMute(&mute);
                level=(int)std::lround(f*10000);quiet=mute || level==0;
                if(SUCCEEDED(endpoint->RegisterControlChangeNotify(events))) active=id;
                else stop();
            }
        }
        CoTaskMemFree(id);dev->Release();
    }
};
