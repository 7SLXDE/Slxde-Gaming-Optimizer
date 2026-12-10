// Orbit Tune AMD control bridge. Documented ADLX APIs only.
// Anti-Lag and power/clock controls intentionally remain game/user controlled.
#include "SDK/ADLXHelper/Windows/Cpp/ADLXHelper.h"
#include "SDK/Include/I3DSettings.h"
#include "SDK/Include/I3DSettings1.h"
#include "SDK/Include/I3DSettings2.h"
#include "SDK/Include/I3DSettings3.h"
#include <windows.h>
#include <cstdio>
#include <cstdlib>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>
using namespace adlx;

namespace {
struct Item { std::string id,gpu,name,desired,current,status; int value=-1,code=0; };
ADLXHelper bridge; std::string selected,requested;
const char* crashStage="startup";
void stage(const char* value){crashStage=value;}
LONG WINAPI crashReport(EXCEPTION_POINTERS* info){
 char message[512]{};const unsigned long code=info&&info->ExceptionRecord?info->ExceptionRecord->ExceptionCode:0;
 const int count=std::snprintf(message,sizeof(message),"AMD ADLX helper crashed during %s (Windows exception 0x%08lX).",crashStage,code);
 DWORD written=0;HANDLE error=GetStdHandle(STD_ERROR_HANDLE);if(error&&error!=INVALID_HANDLE_VALUE&&count>0)WriteFile(error,message,(DWORD)count,&written,nullptr);
 return EXCEPTION_EXECUTE_HANDLER;
}
std::string escape(const std::string& v){std::ostringstream o;for(unsigned char c:v){if(c=='"')o<<"\\\"";else if(c=='\\')o<<"\\\\";else if(c=='\n')o<<"\\n";else if(c=='\r')o<<"\\r";else if(c=='\t')o<<"\\t";else o<<char(c);}return o.str();}
bool pick(const std::string& id){return !selected.empty()&&selected==id;}
int wanted(int target){return requested=="target"?target:std::atoi(requested.c_str());}
void unavailable(std::vector<Item>& out,const std::string& id,const std::string& gpu,const std::string& name,const std::string& desired,ADLX_RESULT r){out.push_back({id,gpu,name,desired,"Unavailable","Unsupported",-1,(int)r});}

template<class T> void boolean(std::vector<Item>& out,const std::string& id,const std::string& gpu,const std::string& name,const T& f,ADLX_RESULT r){
 if(f==nullptr){unavailable(out,id,gpu,name,"Disabled",r);return;}adlx_bool supported=false;r=f->IsSupported(&supported);if(!ADLX_SUCCEEDED(r)||!supported){unavailable(out,id,gpu,name,"Disabled",r);return;}
 adlx_bool enabled=false;r=f->IsEnabled(&enabled);if(!ADLX_SUCCEEDED(r)){out.push_back({id,gpu,name,"Disabled","Unknown","Failed",-1,(int)r});return;}bool before=enabled!=false,after=before;std::string status=before?"Needs change":"Match";
 if(pick(id)){bool next=wanted(0)!=0;r=f->SetEnabled(next);if(ADLX_SUCCEEDED(r)){adlx_bool verify=next;ADLX_RESULT vr=f->IsEnabled(&verify);after=ADLX_SUCCEEDED(vr)?verify!=false:next;status=after==next?(before==next?"Already set":"Applied"):"Failed";}else status="Failed";}
 out.push_back({id,gpu,name,"Disabled",after?"Enabled":"Disabled",status,after?1:0,(int)r});}

void vsync(std::vector<Item>& out,const std::string& id,const std::string& gpu,const IADLX3DWaitForVerticalRefreshPtr& f,ADLX_RESULT r){
 auto target=WFVR_OFF_UNLESS_APP_SPECIFIES;if(f==nullptr){unavailable(out,id,gpu,"Wait for Vertical Refresh","Application controlled",r);return;}adlx_bool supported=false;r=f->IsSupported(&supported);if(!ADLX_SUCCEEDED(r)||!supported){unavailable(out,id,gpu,"Wait for Vertical Refresh","Application controlled",r);return;}
 ADLX_WAIT_FOR_VERTICAL_REFRESH_MODE mode=WFVR_ALWAYS_OFF;r=f->GetMode(&mode);if(!ADLX_SUCCEEDED(r)){out.push_back({id,gpu,"Wait for Vertical Refresh","Application controlled","Unknown","Failed",-1,(int)r});return;}int before=(int)mode;if(pick(id)){mode=(ADLX_WAIT_FOR_VERTICAL_REFRESH_MODE)wanted((int)target);r=f->SetMode(mode);}bool match=mode==target;out.push_back({id,gpu,"Wait for Vertical Refresh","Application controlled",match?"Application controlled":"Driver override",pick(id)?(ADLX_SUCCEEDED(r)?(before==(int)mode?"Already set":"Applied"):"Failed"):(match?"Match":"Needs change"),(int)mode,(int)r});}

void aa(std::vector<Item>& out,const std::string& id,const std::string& gpu,const IADLX3DAntiAliasingPtr& f,ADLX_RESULT r){
 auto target=AA_MODE_USE_APP_SETTINGS;if(f==nullptr){unavailable(out,id,gpu,"Anti-Aliasing Override","Application controlled",r);return;}adlx_bool supported=false;r=f->IsSupported(&supported);if(!ADLX_SUCCEEDED(r)||!supported){unavailable(out,id,gpu,"Anti-Aliasing Override","Application controlled",r);return;}
 ADLX_ANTI_ALIASING_MODE mode=target;r=f->GetMode(&mode);if(!ADLX_SUCCEEDED(r)){out.push_back({id,gpu,"Anti-Aliasing Override","Application controlled","Unknown","Failed",-1,(int)r});return;}int before=(int)mode;if(pick(id)){mode=(ADLX_ANTI_ALIASING_MODE)wanted((int)target);r=f->SetMode(mode);}bool match=mode==target;out.push_back({id,gpu,"Anti-Aliasing Override","Application controlled",match?"Application controlled":"Driver override",pick(id)?(ADLX_SUCCEEDED(r)?(before==(int)mode?"Already set":"Applied"):"Failed"):(match?"Match":"Needs change"),(int)mode,(int)r});}

void tess(std::vector<Item>& out,const std::string& id,const std::string& gpu,const IADLX3DTessellationPtr& f,ADLX_RESULT r){
 auto target=T_MODE_AMD_OPTIMIZED;if(f==nullptr){unavailable(out,id,gpu,"Tessellation Override","AMD optimised",r);return;}adlx_bool supported=false;r=f->IsSupported(&supported);if(!ADLX_SUCCEEDED(r)||!supported){unavailable(out,id,gpu,"Tessellation Override","AMD optimised",r);return;}
 ADLX_TESSELLATION_MODE mode=target;r=f->GetMode(&mode);if(!ADLX_SUCCEEDED(r)){out.push_back({id,gpu,"Tessellation Override","AMD optimised","Unknown","Failed",-1,(int)r});return;}int before=(int)mode;if(pick(id)){mode=(ADLX_TESSELLATION_MODE)wanted((int)target);r=f->SetMode(mode);}bool match=mode==target;out.push_back({id,gpu,"Tessellation Override","AMD optimised",match?"AMD optimised":"Application override",pick(id)?(ADLX_SUCCEEDED(r)?(before==(int)mode?"Already set":"Applied"):"Failed"):(match?"Match":"Needs change"),(int)mode,(int)r});}

void json(bool ok,const std::string& message,const std::vector<Item>& items){std::cout<<"{\"success\":"<<(ok?"true":"false")<<",\"message\":\""<<escape(message)<<"\",\"items\":[";for(size_t i=0;i<items.size();++i){auto&x=items[i];if(i)std::cout<<',';std::cout<<"{\"id\":\""<<escape(x.id)<<"\",\"gpu\":\""<<escape(x.gpu)<<"\",\"name\":\""<<escape(x.name)<<"\",\"desired\":\""<<escape(x.desired)<<"\",\"current\":\""<<escape(x.current)<<"\",\"status\":\""<<escape(x.status)<<"\",\"value\":"<<x.value<<",\"code\":"<<x.code<<'}';}std::cout<<"]}\n";}
}

int main(int argc,char**argv){
 SetUnhandledExceptionFilter(crashReport);
 std::string command=argc>1?argv[1]:"status";const bool coreOnly=command=="status-core";if(command=="set"){if(argc<4){json(false,"Use set <setting-id> <target|numeric-value>.",{});return 2;}selected=argv[2];requested=argv[3];}else if(command!="status"&&command!="--status"&&!coreOnly){json(false,"Use status or set <setting-id> <target|numeric-value>.",{});return 2;}
 std::vector<Item> out;stage("ADLX initialisation");ADLX_RESULT r=bridge.Initialize();if(!ADLX_SUCCEEDED(r)){json(false,"AMD ADLX could not initialise. Install a current AMD Adrenalin driver.",out);return 3;}
 // ADLX requires every acquired interface to be released before Terminate().
 // Keep all smart pointers in this nested scope so their destructors run first.
 {
 stage("AMD system-service discovery");auto system=bridge.GetSystemServices();if(system==nullptr){bridge.Terminate();json(false,"AMD ADLX initialised without exposing its system service.",out);return 4;}
 IADLXGPUListPtr gpus;r=system->GetGPUs(&gpus);IADLX3DSettingsServicesPtr services;stage("AMD 3D-settings service discovery");if(!ADLX_SUCCEEDED(r)||gpus==nullptr||gpus->Empty()||!ADLX_SUCCEEDED(system->Get3DSettingsServices(&services))||services==nullptr){bridge.Terminate();json(false,"No supported AMD GPU or 3D settings service was found.",out);return 4;}
 stage("Radeon Super Resolution discovery");IADLX3DRadeonSuperResolutionPtr rsr;r=services->GetRadeonSuperResolution(&rsr);boolean(out,"rsr","Global","Radeon Super Resolution",rsr,r);IADLX3DSettingsServices1Ptr s1;IADLX3DSettingsServices3Ptr s3;
 if(!coreOnly){stage("AMD Fluid Motion Frames interface discovery");s1=IADLX3DSettingsServices1Ptr(services);if(s1!=nullptr){IADLX3DAMDFluidMotionFramesPtr afmf;r=s1->GetAMDFluidMotionFrames(&afmf);boolean(out,"afmf","Global","AMD Fluid Motion Frames",afmf,r);}else unavailable(out,"afmf","Global","AMD Fluid Motion Frames","Disabled",ADLX_NOT_SUPPORTED);stage("AMD FidelityFX interface discovery");s3=IADLX3DSettingsServices3Ptr(services);}
 int gi=0;for(adlx_uint i=gpus->Begin();i!=gpus->End();++i,++gi){IADLXGPUPtr gpu;if(!ADLX_SUCCEEDED(gpus->At(i,&gpu))||gpu==nullptr)continue;const char*raw=nullptr;gpu->Name(&raw);std::string name=raw?raw:"AMD GPU",suffix=":"+std::to_string(gi);auto id=[&](const char*b){return std::string(b)+suffix;};
  stage("Radeon Boost discovery");IADLX3DBoostPtr boost;r=services->GetBoost(gpu,&boost);boolean(out,id("boost"),name,"Radeon Boost",boost,r);stage("Radeon Chill discovery");IADLX3DChillPtr chill;r=services->GetChill(gpu,&chill);boolean(out,id("chill"),name,"Radeon Chill",chill,r);stage("Radeon Image Sharpening discovery");IADLX3DImageSharpeningPtr sharp;r=services->GetImageSharpening(gpu,&sharp);boolean(out,id("sharpening"),name,"Radeon Image Sharpening",sharp,r);stage("Enhanced Sync discovery");IADLX3DEnhancedSyncPtr sync;r=services->GetEnhancedSync(gpu,&sync);boolean(out,id("enhanced-sync"),name,"Enhanced Sync",sync,r);stage("Frame Rate Target Control discovery");IADLX3DFrameRateTargetControlPtr frtc;r=services->GetFrameRateTargetControl(gpu,&frtc);boolean(out,id("frtc"),name,"Frame Rate Target Control",frtc,r);stage("Morphological Anti-Aliasing discovery");IADLX3DMorphologicalAntiAliasingPtr mlaa;r=services->GetMorphologicalAntiAliasing(gpu,&mlaa);boolean(out,id("mlaa"),name,"Morphological Anti-Aliasing",mlaa,r);stage("Anisotropic Filtering discovery");IADLX3DAnisotropicFilteringPtr af;r=services->GetAnisotropicFiltering(gpu,&af);boolean(out,id("anisotropic"),name,"Anisotropic Filtering Override",af,r);stage("vertical-refresh discovery");IADLX3DWaitForVerticalRefreshPtr v;r=services->GetWaitForVerticalRefresh(gpu,&v);vsync(out,id("vsync"),name,v,r);stage("anti-aliasing discovery");IADLX3DAntiAliasingPtr a;r=services->GetAntiAliasing(gpu,&a);aa(out,id("aa"),name,a,r);stage("tessellation discovery");IADLX3DTessellationPtr t;r=services->GetTessellation(gpu,&t);tess(out,id("tessellation"),name,t,r);
  if(!coreOnly&&s3!=nullptr){stage("AMD FSR driver-upscaling discovery");IADLX3DFidelityFXSuperResolutionPtr fsr;r=s3->GetFidelityFXSuperResolution(gpu,&fsr);boolean(out,id("fsr-upscaling"),name,"AMD FSR Driver Upscaling",fsr,r);stage("AMD FSR frame-generation discovery");IADLX3DFidelityFXFrameGenUpgradePtr fg;r=s3->GetFidelityFXFrameGenUpgrade(gpu,&fg);boolean(out,id("fsr-framegen"),name,"AMD FSR Frame Generation",fg,r);}else if(!coreOnly){unavailable(out,id("fsr-upscaling"),name,"AMD FSR Driver Upscaling","Disabled",ADLX_NOT_SUPPORTED);unavailable(out,id("fsr-framegen"),name,"AMD FSR Frame Generation","Disabled",ADLX_NOT_SUPPORTED);}}
 }
 stage("ADLX shutdown");
 bridge.Terminate();
 bool ok=selected.empty();
 if(!selected.empty())for(const auto& item:out)if(item.id==selected){ok=item.status!="Failed"&&item.status!="Unsupported";break;}
 json(ok,selected.empty()?"AMD controls scanned.":(ok?"AMD control processed.":"The AMD driver rejected or does not support that control."),out);return ok?0:5;
}
