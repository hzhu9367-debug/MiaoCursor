#pragma once
#include "cat.h"
#include <windows.h>
#include <gdiplus.h>
#include <vector>

constexpr int panelW=628, panelH=602;
enum Control { none=-1, pauseCat=0, newCat=1, prevPage=2, nextPage=3, firstCat=4, sizeSlide=8,
               firstAct=9, soundSwitch=21, goldSwitch=22, quitButton=23, buttonCount=24 };
struct View {
    std::vector<Coat> cats;
    int selection=0, page=0, size=58;
    bool paused=false, sound=true, golden=false, hotkey=false;
    int hover=none, focus=none, demo=-1;
    Action live=Action::idle;
    CatPose pose;
    bool muted=false;
};
int hitTest(const View& v, float x,float y);
bool enabled(const View& v,int i);
void drawPanel(Gdiplus::Graphics& g,const View& v,bool previewOnly);
bool chooseNewCat(HWND owner,Coat& result);
