#define _WIN32_WINNT 0x0A00
#include <algorithm>
#define _UNICODE
#include <windows.h>
#include <commdlg.h>
#include <shlobj.h>
#include <string>
#include "flutter_windows.h"

static HWND parent=nullptr,child=nullptr;
static FlutterDesktopViewControllerRef controller=nullptr;
extern "C" __declspec(dllexport) int origon_picker(wchar_t *result, int count,const wchar_t *name,int multiple){
  if(multiple==2){
    BROWSEINFOW info={}; info.hwndOwner=parent;info.ulFlags=BIF_RETURNONLYFSDIRS|BIF_NEWDIALOGSTYLE;
    auto *selected=SHBrowseForFolderW(&info);
    if(!selected)return 0;
    int ok=SHGetPathFromIDListW(selected,result);CoTaskMemFree(selected);return ok;
  }
  OPENFILENAMEW p={};p.lStructSize=sizeof(p);p.hwndOwner=parent;p.lpstrFile=result;p.nMaxFile=count;
  p.lpstrFilter=L"All files\0*.*\0\0";p.Flags=OFN_EXPLORER|OFN_NOCHANGEDIR|OFN_PATHMUSTEXIST;
  if(name&&name[0]){
    lstrcpynW(result,name,count);p.Flags|=OFN_OVERWRITEPROMPT;
    return GetSaveFileNameW(&p)!=0;
  }
  p.Flags|=OFN_FILEMUSTEXIST|(multiple?OFN_ALLOWMULTISELECT:0);
  return GetOpenFileNameW(&p)!=0;
}
static LRESULT CALLBACK windowProc(HWND h,UINT m,WPARAM a,LPARAM b){
 LRESULT ret=0;
 if(controller&&FlutterDesktopViewControllerHandleTopLevelWindowProc(controller,h,m,a,b,&ret))return ret;
 switch(m){
 case WM_SIZE:
  if(child)MoveWindow(child,0,0,LOWORD(b),HIWORD(b),TRUE);
  return 0;
 case WM_GETMINMAXINFO:{
  MINMAXINFO* p=(MINMAXINFO*)b;
  p->ptMinTrackSize.x=MulDiv(838,GetDpiForWindow(h),96);p->ptMinTrackSize.y=MulDiv(636,GetDpiForWindow(h),96);
  return 0;}
 case WM_DPICHANGED:{
  RECT *r=(RECT*)b;SetWindowPos(h,0,r->left,r->top,r->right-r->left,r->bottom-r->top,SWP_NOZORDER);return 0;}
 case WM_SETFOCUS:if(child)SetFocus(child);return 0;
 case WM_DESTROY:PostQuitMessage(0);return 0;
 }
 return DefWindowProcW(h,m,a,b);
}
int WINAPI wWinMain(HINSTANCE inst,HINSTANCE,LPWSTR,int show){
 SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
 CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
 WNDCLASSW w={};w.hInstance=inst;w.hCursor=LoadCursor(nullptr,IDC_ARROW);w.hIcon=LoadIconW(inst,MAKEINTRESOURCEW(1));
 w.lpfnWndProc=windowProc;w.lpszClassName=L"OrigonWindow";RegisterClassW(&w);
 RECT bounds={};SystemParametersInfoW(SPI_GETWORKAREA,0,&bounds,0);
 int width=std::min<int>(bounds.right-bounds.left,MulDiv(1220,GetDpiForSystem(),96));
 int height=std::min<int>(bounds.bottom-bounds.top,MulDiv(810,GetDpiForSystem(),96));
 parent=CreateWindowExW(0,w.lpszClassName,L"Origon",WS_OVERLAPPEDWINDOW|WS_CLIPCHILDREN,(bounds.left+bounds.right-width)/2,(bounds.top+bounds.bottom-height)/2,width,height,nullptr,nullptr,inst,nullptr);
 if(!parent)return 1;
 FlutterDesktopEngineProperties props={};
 props.assets_path=L"data\\flutter_assets";props.icu_data_path=L"data\\icudtl.dat";props.aot_library_path=L"data\\app.so";
 auto *engine=FlutterDesktopEngineCreate(&props);
 if(!engine)return 2;
 RECT client;GetClientRect(parent,&client);
 controller=FlutterDesktopViewControllerCreate(client.right,client.bottom,engine);
 if(!controller)return 3;
 child=FlutterDesktopViewGetHWND(FlutterDesktopViewControllerGetView(controller));
 SetParent(child,parent);MoveWindow(child,0,0,client.right,client.bottom,TRUE);
 ShowWindow(parent,show);SetFocus(child);
 FlutterDesktopViewControllerForceRedraw(controller);
 MSG msg;
 while(GetMessageW(&msg,nullptr,0,0)>0){TranslateMessage(&msg);DispatchMessageW(&msg);}
 FlutterDesktopViewControllerDestroy(controller);
 CoUninitialize();return 0;
}
