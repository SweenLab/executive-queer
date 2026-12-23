#!/usr/bin/env python3
"""Generate the checked-in Xcode project. No third-party generator required."""
import hashlib, json, plistlib
from pathlib import Path
root = Path(__file__).resolve().parents[1]
out = root/'ExecutiveQueer.xcodeproj'
out.mkdir(exist_ok=True)
resources = root/'Resources'
def plist(name, value):
    (resources/name).write_bytes(plistlib.dumps(value,sort_keys=False))
base={'CFBundleDevelopmentRegion':'$(DEVELOPMENT_LANGUAGE)','CFBundleExecutable':'$(EXECUTABLE_NAME)','CFBundleIdentifier':'$(PRODUCT_BUNDLE_IDENTIFIER)','CFBundleInfoDictionaryVersion':'6.0','CFBundleName':'$(PRODUCT_NAME)','CFBundleDisplayName':'Executive Queer','CFBundlePackageType':'$(PRODUCT_BUNDLE_PACKAGE_TYPE)','CFBundleShortVersionString':'$(MARKETING_VERSION)','CFBundleVersion':'$(CURRENT_PROJECT_VERSION)'}
app={**base,'CFBundleURLTypes':[{'CFBundleURLName':'org.sweenlab.executive-queer.capture','CFBundleURLSchemes':['executivequeer']}],
     'NSMicrophoneUsageDescription':'Dictate ideas into your inbox.','NSSpeechRecognitionUsageDescription':'Transcribe your ideas on this device.','NSLocalNetworkUsageDescription':'Connect to your own Plan server on your local network or tailnet.'}
plist('iOS-Info.plist',{**app,'UILaunchScreen':{},'UIApplicationSupportsIndirectInputEvents':True,'UIApplicationSceneManifest':{'UIApplicationSupportsMultipleScenes':True},'UISupportedInterfaceOrientations':['UIInterfaceOrientationPortrait','UIInterfaceOrientationLandscapeLeft','UIInterfaceOrientationLandscapeRight'],'UISupportedInterfaceOrientations~ipad':['UIInterfaceOrientationPortrait','UIInterfaceOrientationPortraitUpsideDown','UIInterfaceOrientationLandscapeLeft','UIInterfaceOrientationLandscapeRight']})
plist('macOS-Info.plist',{**app,'LSMinimumSystemVersion':'$(MACOSX_DEPLOYMENT_TARGET)','NSPrincipalClass':'NSApplication','NSHighResolutionCapable':True})
plist('Widget-Info.plist',{**base,'CFBundleDisplayName':'Quick capture','NSExtension':{'NSExtensionPointIdentifier':'com.apple.widgetkit-extension'}})
plist('Share-Info.plist',{**base,'CFBundleDisplayName':'Executive Queer','NSExtension':{'NSExtensionPointIdentifier':'com.apple.share-services','NSExtensionPrincipalClass':'$(PRODUCT_MODULE_NAME).ShareController','NSExtensionAttributes':{'NSExtensionActivationRule':{'NSExtensionActivationSupportsText':True,'NSExtensionActivationSupportsWebURLWithMaxCount':1}}}})
group={'com.apple.security.application-groups':['group.org.sweenlab.executive-queer']}
plist('iOS.entitlements',group);plist('Share.entitlements',group)
plist('macOS.entitlements',{'com.apple.security.app-sandbox':True,'com.apple.security.network.client':True,'com.apple.security.device.audio-input':True,'com.apple.security.files.user-selected.read-only':True})
def uid(name):return hashlib.sha256(name.encode()).hexdigest()[:24].upper()
objects={}
def put(key,isa,**fields):
    i=uid(key);objects[i]={'isa':isa,**fields};return i
class Ref(str):pass
def ref(value):return Ref(value)
def refs(values):return [ref(v) for v in values]
def fmt(value):
    if isinstance(value,Ref):return str(value)
    if isinstance(value,str):return json.dumps(value,ensure_ascii=False)
    if isinstance(value,bool):return '1' if value else '0'
    if isinstance(value,int):return str(value)
    if isinstance(value,list):return '('+','.join(fmt(x) for x in value)+')'
    if isinstance(value,dict):return '{'+' '.join(f'{k} = {fmt(v)};' for k,v in value.items())+'}'
    raise TypeError(value)
source_files=sorted(str(p.relative_to(root)) for d in ['App','Models','Services','Stores','Support','Views'] for p in (root/d).glob('*.swift'))
extension_files=['Extensions/Widget/CaptureWidget.swift','Extensions/Share/ShareController.swift']
all_files=source_files+extension_files+['Resources/Assets.xcassets']+[str(p.relative_to(root)) for p in resources.glob('*.plist')]+[str(p.relative_to(root)) for p in resources.glob('*.entitlements')]
file_refs={}
for path in all_files:
    kind='sourcecode.swift' if path.endswith('.swift') else 'folder.assetcatalog' if path.endswith('.xcassets') else 'text.plist.xml'
    file_refs[path]=put('file:'+path,'PBXFileReference',lastKnownFileType=kind,path=path,sourceTree='<group>')
project_id=uid('project')
targets=[('ExecutiveQueer-iOS','Executive Queer','iOS','application',source_files),('ExecutiveQueer-macOS','Executive Queer','macOS','application',source_files),('CaptureWidget','CaptureWidget','Widget','app-extension',[extension_files[0]]),('ShareCapture','ShareCapture','Share','app-extension',[extension_files[1],'Services/CaptureStaging.swift'])]
products={}
for name,product,platform,kind,files in targets:
    extension=kind=='app-extension'
    products[name]=put('product:'+name,'PBXFileReference',explicitFileType='wrapper.app-extension' if extension else 'wrapper.application',includeInIndex=0,path=product+('.appex' if extension else '.app'),sourceTree='BUILT_PRODUCTS_DIR')
products_group=put('products','PBXGroup',children=refs(products.values()),name='Products',sourceTree='<group>')
main=put('main','PBXGroup',children=refs(list(file_refs.values())+[products_group]),sourceTree='<group>')
def configlist(name,settings):
    configs=[]
    for mode in ['Debug','Release']:
        b=dict(settings)
        b.update({'SWIFT_OPTIMIZATION_LEVEL':'-Onone' if mode=='Debug' else '-O','DEBUG_INFORMATION_FORMAT':'dwarf' if mode=='Debug' else 'dwarf-with-dsym'})
        if mode=='Debug':b['SWIFT_ACTIVE_COMPILATION_CONDITIONS']='DEBUG'
        configs.append(put(name+':'+mode,'XCBuildConfiguration',buildSettings=b,name=mode))
    return put(name+':configs','XCConfigurationList',buildConfigurations=refs(configs),defaultConfigurationIsVisible=0,defaultConfigurationName='Release')
project_config=configlist('project',{'CLANG_ENABLE_MODULES':'YES','SWIFT_VERSION':'5.0','MARKETING_VERSION':'1.0.0','CURRENT_PROJECT_VERSION':'1','CODE_SIGN_STYLE':'Automatic','ENABLE_USER_SCRIPT_SANDBOXING':'YES'})
target_ids=[]
for name,product,platform,kind,files in targets:
    extension=kind=='app-extension'
    mac=platform=='macOS'
    files_ids=[put('build:'+name+':'+p,'PBXBuildFile',fileRef=ref(file_refs[p])) for p in files]
    sources=put(name+':sources','PBXSourcesBuildPhase',buildActionMask=2147483647,files=refs(files_ids),runOnlyForDeploymentPostprocessing=0)
    frameworks=put(name+':frameworks','PBXFrameworksBuildPhase',buildActionMask=2147483647,files=[],runOnlyForDeploymentPostprocessing=0)
    generated_resources=[]
    if not extension:
        generated_resources.append(put('assets:'+name,'PBXBuildFile',fileRef=ref(file_refs['Resources/Assets.xcassets'])))
    resource_phase=put(name+':resources','PBXResourcesBuildPhase',buildActionMask=2147483647,files=refs(generated_resources),runOnlyForDeploymentPostprocessing=0)
    phases=[sources,frameworks,resource_phase];deps=[]
    if platform=='iOS':
        embedded=[]
        for child in ['CaptureWidget','ShareCapture']:
            proxy=put('proxy:'+child,'PBXContainerItemProxy',containerPortal=ref(project_id),proxyType=1,remoteGlobalIDString=ref(uid('target:'+child)),remoteInfo=child)
            dep=put('dependency:'+child,'PBXTargetDependency',target=ref(uid('target:'+child)),targetProxy=ref(proxy));deps.append(dep)
            embedded.append(put('embed:'+child,'PBXBuildFile',fileRef=ref(products[child]),settings={'ATTRIBUTES':['RemoveHeadersOnCopy','CodeSignOnCopy']}))
        phases.append(put('embed:extensions','PBXCopyFilesBuildPhase',buildActionMask=2147483647,dstPath='',dstSubfolderSpec=13,files=refs(embedded),name='Embed App Extensions',runOnlyForDeploymentPostprocessing=0))
    bundle='org.sweenlab.executive-queer'+({'Widget':'.widget','Share':'.share'}.get(platform,''))
    settings={'PRODUCT_NAME':product,'PRODUCT_BUNDLE_IDENTIFIER':bundle,'GENERATE_INFOPLIST_FILE':'NO','INFOPLIST_FILE':'Resources/'+platform+'-Info.plist',
              'SDKROOT':'macosx' if mac else 'iphoneos','SUPPORTED_PLATFORMS':'macosx' if mac else 'iphoneos iphonesimulator',
              'MACOSX_DEPLOYMENT_TARGET':'14.0','IPHONEOS_DEPLOYMENT_TARGET':'17.0','SWIFT_VERSION':'5.0','SWIFT_EMIT_LOC_STRINGS':'YES',
              'LD_RUNPATH_SEARCH_PATHS':['$(inherited)','@executable_path/../Frameworks' if mac else '@executable_path/Frameworks']}
    if not mac:settings['TARGETED_DEVICE_FAMILY']='1,2'
    if not extension:settings.update({'ASSETCATALOG_COMPILER_APPICON_NAME':'AppIcon','ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME':'AccentColor'})
    if platform in ['iOS','macOS','Share']:settings['CODE_SIGN_ENTITLEMENTS']='Resources/'+platform+'.entitlements'
    if extension:settings.update({'APPLICATION_EXTENSION_API_ONLY':'YES','SKIP_INSTALL':'YES'})
    if mac:settings.update({'ENABLE_APP_SANDBOX':'YES','ENABLE_HARDENED_RUNTIME':'YES'})
    configs=configlist(name,settings)
    target_ids.append(put('target:'+name,'PBXNativeTarget',buildConfigurationList=ref(configs),buildPhases=refs(phases),buildRules=[],dependencies=refs(deps),name=name,productName=product,productReference=ref(products[name]),productType='com.apple.product-type.'+kind))
put('project','PBXProject',attributes={'LastSwiftUpdateCheck':'1600','LastUpgradeCheck':'1600','BuildIndependentTargetsInParallel':'YES'},buildConfigurationList=ref(project_config),compatibilityVersion='Xcode 14.0',developmentRegion='en',hasScannedForEncodings=0,knownRegions=['en','Base'],mainGroup=ref(main),productRefGroup=ref(products_group),projectDirPath='',projectRoot='',targets=refs(target_ids))
lines=['// !$*UTF8*$!','{','archiveVersion = 1;','classes = {};','objectVersion = 56;','objects = {']
for key,obj in objects.items():lines.append(f'  {key} = {fmt(obj)};')
lines+=['};',f'rootObject = {project_id};','}']
(out/'project.pbxproj').write_text('\n'.join(lines)+'\n')
schemes=out/'xcshareddata/xcschemes';schemes.mkdir(parents=True,exist_ok=True)
for target in targets[:2]:
    name,product,*_=target
    buildref=f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid("target:"+name)}" BuildableName="{product}.app" BlueprintName="{name}" ReferencedContainer="container:ExecutiveQueer.xcodeproj"/>'
    xml=f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.7">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="NO" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{buildref}</BuildActionEntry></BuildActionEntries></BuildAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildref}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release"><BuildableProductRunnable runnableDebuggingMode="0">{buildref}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>'''
    (schemes/(name+'.xcscheme')).write_text(xml)
