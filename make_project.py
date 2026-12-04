"""Regenerate the checked-in Rotation Lab Xcode project."""
from pathlib import Path
import json

ROOT = Path(__file__).resolve().parent
project = ROOT / 'RotationLab.xcodeproj'
project.mkdir(exist_ok=True)
objects = {}
def ident(n): return f'{n:024X}'
def add(n, value): objects[ident(n)] = value; return ident(n)
def ref(n): return ident(n)

add(1, {'isa':'PBXProject','attributes':{'BuildIndependentTargetsInParallel':'YES','LastUpgradeCheck':'2720',
        'TargetAttributes':{ref(10):{'CreatedOnToolsVersion':'27.2'},
                            ref(11):{'CreatedOnToolsVersion':'27.2','TestTargetID':ref(10)}}},
        'buildConfigurationList':ref(20),'compatibilityVersion':'Xcode 14.0','developmentRegion':'en',
        'hasScannedForEncodings':'0','knownRegions':['en','Base'],'mainGroup':ref(2),'productRefGroup':ref(3),
        'projectDirPath':'','projectRoot':'','targets':[ref(10),ref(11)]})
add(2,{'isa':'PBXGroup','children':[ref(4),ref(12),ref(13),ref(9),ref(5),ref(8),ref(3)],'sourceTree':'<group>'})
add(3,{'isa':'PBXGroup','children':[ref(6),ref(7)],'name':'Products','sourceTree':'<group>'})
add(4,{'isa':'PBXFileReference','lastKnownFileType':'sourcecode.swift','path':'App/RotationLab.swift','sourceTree':'<group>'})
add(5,{'isa':'PBXFileReference','lastKnownFileType':'sourcecode.swift','path':'Tests/RotationLabTests.swift','sourceTree':'<group>'})
add(6,{'isa':'PBXFileReference','explicitFileType':'wrapper.application','includeInIndex':'0','path':'RotationLab.app','sourceTree':'BUILT_PRODUCTS_DIR'})
add(7,{'isa':'PBXFileReference','explicitFileType':'wrapper.cfbundle','includeInIndex':'0','path':'RotationLabTests.xctest','sourceTree':'BUILT_PRODUCTS_DIR'})
add(8,{'isa':'PBXFileReference','lastKnownFileType':'folder.assetcatalog','path':'App/Assets.xcassets','sourceTree':'<group>'})
add(9,{'isa':'PBXFileReference','lastKnownFileType':'sourcecode.metal','path':'App/Road.metal','sourceTree':'<group>'})
add(12,{'isa':'PBXFileReference','lastKnownFileType':'sourcecode.swift','path':'App/MenuLayout.swift','sourceTree':'<group>'})
add(13,{'isa':'PBXFileReference','lastKnownFileType':'sourcecode.swift','path':'App/MetalMenu.swift','sourceTree':'<group>'})
for n,fileref in [(30,4),(31,5),(32,8),(33,9),(34,12),(35,12),(36,13)]:add(n,{'isa':'PBXBuildFile','fileRef':ref(fileref)})
for n,isa,files in [(40,'PBXSourcesBuildPhase',[30,33,34,36]),(41,'PBXSourcesBuildPhase',[31,35]),(42,'PBXFrameworksBuildPhase',[]),(43,'PBXFrameworksBuildPhase',[]),(44,'PBXResourcesBuildPhase',[32]),(45,'PBXResourcesBuildPhase',[])]:
 add(n,{'isa':isa,'buildActionMask':'2147483647','files':[ref(x) for x in files],'runOnlyForDeploymentPostprocessing':'0'})
add(10,{'isa':'PBXNativeTarget','buildConfigurationList':ref(21),'buildPhases':[ref(40),ref(42),ref(44)],'buildRules':[],'dependencies':[],
        'name':'RotationLab','productName':'RotationLab','productReference':ref(6),'productType':'com.apple.product-type.application'})
add(11,{'isa':'PBXNativeTarget','buildConfigurationList':ref(22),'buildPhases':[ref(41),ref(43),ref(45)],'buildRules':[],'dependencies':[ref(51)],
        'name':'RotationLabTests','productName':'RotationLabTests','productReference':ref(7),'productType':'com.apple.product-type.bundle.ui-testing'})
add(50,{'isa':'PBXContainerItemProxy','containerPortal':ref(1),'proxyType':'1','remoteGlobalIDString':ref(10),'remoteInfo':'RotationLab'})
add(51,{'isa':'PBXTargetDependency','target':ref(10),'targetProxy':ref(50)})
common={'CLANG_ENABLE_MODULES':'YES','SDKROOT':'iphoneos','IPHONEOS_DEPLOYMENT_TARGET':'26.0','SWIFT_VERSION':'5.0',
        'TARGETED_DEVICE_FAMILY':'1,2','SUPPORTED_PLATFORMS':'iphoneos iphonesimulator','CODE_SIGN_STYLE':'Automatic',
        'ENABLE_USER_SCRIPT_SANDBOXING':'YES'}
app={'PRODUCT_BUNDLE_IDENTIFIER':'org.example.rotationlab','PRODUCT_NAME':'$(TARGET_NAME)',
     'INFOPLIST_FILE':'App/Info.plist','ASSETCATALOG_COMPILER_APPICON_NAME':'AppIcon','GENERATE_INFOPLIST_FILE':'NO',
     'LD_RUNPATH_SEARCH_PATHS':['$(inherited)','@executable_path/Frameworks'],'SWIFT_EMIT_LOC_STRINGS':'NO'}
test={'PRODUCT_BUNDLE_IDENTIFIER':'org.example.rotationlab.tests','PRODUCT_NAME':'$(TARGET_NAME)',
      'GENERATE_INFOPLIST_FILE':'YES','TEST_TARGET_NAME':'RotationLab',
      'LD_RUNPATH_SEARCH_PATHS':['$(inherited)','@executable_path/Frameworks','@loader_path/Frameworks']}
for listid,first,settings in [(20,60,{}),(21,62,app),(22,64,test)]:
 for i,name in enumerate(['Debug','Release']):
  options=common|settings|{'SWIFT_OPTIMIZATION_LEVEL':'-Onone' if name=='Debug' else '-O','DEBUG_INFORMATION_FORMAT':'dwarf-with-dsym'}
  if name=='Debug':options['SWIFT_ACTIVE_COMPILATION_CONDITIONS']='DEBUG'
  add(first+i,{'isa':'XCBuildConfiguration','buildSettings':options,'name':name})
 add(listid,{'isa':'XCConfigurationList','buildConfigurations':[ref(first),ref(first+1)],'defaultConfigurationIsVisible':'0','defaultConfigurationName':'Release'})

def serialize(value):
 if isinstance(value,dict):return '{'+''.join(json.dumps(k)+' = '+serialize(v)+';\n' for k,v in value.items())+'}'
 if isinstance(value,list):return '('+','.join(serialize(v) for v in value)+')'
 return json.dumps(str(value))
body={'archiveVersion':'1','classes':{},'objectVersion':'56','objects':objects,'rootObject':ref(1)}
(project/'project.pbxproj').write_text('// !$*UTF8*$!\n'+serialize(body)+'\n')
scheme=project/'xcshareddata/xcschemes';scheme.mkdir(parents=True,exist_ok=True)
scheme.joinpath('RotationLab.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2720" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
<BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ref(10)}" BuildableName="RotationLab.app" BlueprintName="RotationLab" ReferencedContainer="container:RotationLab.xcodeproj"/></BuildActionEntry>
<BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="YES"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ref(11)}" BuildableName="RotationLabTests.xctest" BlueprintName="RotationLabTests" ReferencedContainer="container:RotationLab.xcodeproj"/></BuildActionEntry>
</BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ref(11)}" BuildableName="RotationLabTests.xctest" BlueprintName="RotationLabTests" ReferencedContainer="container:RotationLab.xcodeproj"/></TestableReference></Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugServiceExtension="internal" allowLocationSimulation="NO"><BuildableProductRunnable runnableDebuggingMode="0"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ref(10)}" BuildableName="RotationLab.app" BlueprintName="RotationLab" ReferencedContainer="container:RotationLab.xcodeproj"/></BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugServiceExtension="internal"/>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>''')
print('Generated standalone RotationLab.xcodeproj only.')
