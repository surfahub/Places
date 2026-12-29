#!/usr/bin/env python3
"""Generate deterministic Xcode project references with Python standard library."""
from pathlib import Path
from hashlib import sha256
import json
import xml.etree.ElementTree as ET
root = Path(__file__).resolve().parent.parent
objects = {}
def identity(label): return sha256(label.encode()).hexdigest()[:24].upper()
def put(label, **fields):
    identifier = identity(label); objects[identifier] = fields; return identifier

def file(path, kind):
    return put('ref '+path, isa='PBXFileReference', lastKnownFileType=kind, path=path, sourceTree='<group>')

def phase(label, kind, refs):
    items=[put(label+str(i),isa='PBXBuildFile',fileRef=ref) for i,ref in enumerate(refs)]
    return put(label,isa=kind,buildActionMask=2147483647,files=items,runOnlyForDeploymentPostprocessing=0)

base=dict(SWIFT_VERSION='6.0',SWIFT_STRICT_CONCURRENCY='complete',SDKROOT='iphoneos',SUPPORTED_PLATFORMS='iphoneos iphonesimulator',IPHONEOS_DEPLOYMENT_TARGET='17.0',TARGETED_DEVICE_FAMILY='1,2',CODE_SIGN_STYLE='Automatic',GENERATE_INFOPLIST_FILE='YES',MARKETING_VERSION='1.0',CURRENT_PROJECT_VERSION='1',CLANG_ENABLE_MODULES='YES',ENABLE_USER_SCRIPT_SANDBOXING='YES')
def configurations(label, values):
    refs=[]
    for name in ('Debug','Release'):
        s=dict(values)
        if name=='Debug':s.update(SWIFT_OPTIMIZATION_LEVEL='-Onone',SWIFT_ACTIVE_COMPILATION_CONDITIONS='DEBUG',ENABLE_TESTABILITY='YES',ONLY_ACTIVE_ARCH='YES',DEBUG_INFORMATION_FORMAT='dwarf')
        else:s.update(SWIFT_OPTIMIZATION_LEVEL='-O',DEBUG_INFORMATION_FORMAT='dwarf-with-dsym')
        refs.append(put(label+name,isa='XCBuildConfiguration',name=name,buildSettings=s))
    return put(label+' configurations',isa='XCConfigurationList',buildConfigurations=refs,defaultConfigurationIsVisible=0,defaultConfigurationName='Release')

sources=[file(str(p.relative_to(root)), 'sourcecode.swift') for p in sorted((root/'Places').rglob('*.swift'))]
resources=[file('Places/Resources/Assets.xcassets','folder.assetcatalog'),file('Places/Resources/PrivacyInfo.xcprivacy','text.xml')]
unit=[file(str(p.relative_to(root)), 'sourcecode.swift') for p in sorted((root/'Tests/Unit').glob('*.swift'))]
ui=[file(str(p.relative_to(root)), 'sourcecode.swift') for p in sorted((root/'Tests/UI').glob('*.swift'))]
products={};targets={};project=identity('project')
def target(name,product,kind,source_refs,resource_refs,settings,deps=()):
    pr=put('product '+name,isa='PBXFileReference',explicitFileType='wrapper.application' if kind.endswith('.application') else 'wrapper.cfbundle',path=product,sourceTree='BUILT_PRODUCTS_DIR',includeInIndex=0)
    products[name]=pr
    phases=[phase(name+' source','PBXSourcesBuildPhase',source_refs),phase(name+' framework','PBXFrameworksBuildPhase',[]),phase(name+' resource','PBXResourcesBuildPhase',resource_refs)]
    dependencies=[]
    for dep in deps:
        proxy=put(name+' proxy '+dep,isa='PBXContainerItemProxy',containerPortal=project,proxyType=1,remoteGlobalIDString=targets[dep],remoteInfo=dep)
        dependencies.append(put(name+' dep '+dep,isa='PBXTargetDependency',target=targets[dep],targetProxy=proxy))
    t=put('target '+name,isa='PBXNativeTarget',name=name,productName=name,productReference=pr,productType=kind,buildConfigurationList=configurations(name,dict(base,PRODUCT_NAME=name,**settings)),buildPhases=phases,buildRules=[],dependencies=dependencies)
    targets[name]=t;return t
app=target('Places','Places.app','com.apple.product-type.application',sources,resources,dict(PRODUCT_BUNDLE_IDENTIFIER='com.surfahub.places',ASSETCATALOG_COMPILER_APPICON_NAME='AppIcon',INFOPLIST_KEY_CFBundleDisplayName='Places',INFOPLIST_KEY_UIApplicationSceneManifest_Generation='YES',INFOPLIST_KEY_UILaunchScreen_Generation='YES',INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone='UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight',INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad='UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight',SKIP_INSTALL='NO'))
unit_id=target('PlacesTests','PlacesTests.xctest','com.apple.product-type.bundle.unit-test',unit,[],dict(PRODUCT_BUNDLE_IDENTIFIER='com.surfahub.places.tests',TEST_HOST='$(BUILT_PRODUCTS_DIR)/Places.app/Places',BUNDLE_LOADER='$(TEST_HOST)',LD_RUNPATH_SEARCH_PATHS=['$(inherited)','@executable_path/Frameworks','@loader_path/Frameworks'],SKIP_INSTALL='YES'),['Places'])
ui_id=target('PlacesUITests','PlacesUITests.xctest','com.apple.product-type.bundle.ui-testing',ui,[],dict(PRODUCT_BUNDLE_IDENTIFIER='com.surfahub.places.uitests',TEST_TARGET_NAME='Places',SKIP_INSTALL='YES'),['Places'])
pg=put('products',isa='PBXGroup',name='Products',children=list(products.values()),sourceTree='<group>')
mg=put('main group',isa='PBXGroup',children=sources+resources+unit+ui+[pg],sourceTree='<group>')
put('project',isa='PBXProject',attributes=dict(LastSwiftUpdateCheck='2700',LastUpgradeCheck='2700',BuildIndependentTargetsInParallel='YES',TargetAttributes={app:{'CreatedOnToolsVersion':'27.0'},unit_id:{'TestTargetID':app},ui_id:{'TestTargetID':app}}),buildConfigurationList=configurations('project',base),compatibilityVersion='Xcode 14.0',developmentRegion='en',hasScannedForEncodings=0,knownRegions=['en','Base'],mainGroup=mg,productRefGroup=pg,projectDirPath='',projectRoot='',targets=list(targets.values()))
def encode(value, depth=0):
    tab='\t'*depth
    if isinstance(value,dict): return '{\n'+''.join(tab+'\t'+encode(k)+' = '+encode(v,depth+1)+';\n' for k,v in value.items())+tab+'}'
    if isinstance(value,list): return '(\n'+''.join(tab+'\t'+encode(v,depth+1)+',\n' for v in value)+tab+')'
    if isinstance(value,int):return str(value)
    return json.dumps(value)
(root/'Places.xcodeproj/project.pbxproj').write_text('// !$*UTF8*$!\n'+encode(dict(archiveVersion=1,classes={},objectVersion=56,objects=objects,rootObject=project))+'\n')

def buildref(parent,name):
    return ET.SubElement(parent,'BuildableReference',BuildableIdentifier='primary',BlueprintIdentifier=targets[name],BuildableName=objects[products[name]]['path'],BlueprintName=name,ReferencedContainer='container:Places.xcodeproj')
scheme=ET.Element('Scheme',LastUpgradeVersion='2700',version='1.7')
entries=ET.SubElement(ET.SubElement(scheme,'BuildAction',parallelizeBuildables='YES',buildImplicitDependencies='YES'),'BuildActionEntries')
buildref(ET.SubElement(entries,'BuildActionEntry',buildForTesting='YES',buildForRunning='YES',buildForProfiling='YES',buildForArchiving='YES',buildForAnalyzing='YES'),'Places')
tests=ET.SubElement(ET.SubElement(scheme,'TestAction',buildConfiguration='Debug',selectedDebuggerIdentifier='Xcode.DebuggerFoundation.Debugger.LLDB',selectedLauncherIdentifier='Xcode.DebuggerFoundation.Launcher.LLDB',shouldUseLaunchSchemeArgsEnv='YES'),'Testables')
for name in ('PlacesTests','PlacesUITests'):buildref(ET.SubElement(tests,'TestableReference',skipped='NO'),name)
launch=ET.SubElement(scheme,'LaunchAction',buildConfiguration='Debug',selectedDebuggerIdentifier='Xcode.DebuggerFoundation.Debugger.LLDB',selectedLauncherIdentifier='Xcode.DebuggerFoundation.Launcher.LLDB',launchStyle='0',useCustomWorkingDirectory='NO',ignoresPersistentStateOnLaunch='NO',debugDocumentVersioning='YES',allowLocationSimulation='YES')
buildref(ET.SubElement(launch,'BuildableProductRunnable',runnableDebuggingMode='0'),'Places')
ET.SubElement(scheme,'ProfileAction',buildConfiguration='Release');ET.SubElement(scheme,'AnalyzeAction',buildConfiguration='Debug');ET.SubElement(scheme,'ArchiveAction',buildConfiguration='Release',revealArchiveInOrganizer='YES');ET.indent(scheme)
(root/'Places.xcodeproj/xcshareddata/xcschemes/Places.xcscheme').write_text(ET.tostring(scheme,encoding='unicode')+'\n')
