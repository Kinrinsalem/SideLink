#!/usr/bin/env python3
"""Generate the dependency-free Xcode project using only Python's standard library."""
from pathlib import Path
import hashlib
import json
import plistlib

ROOT = Path(__file__).resolve().parent.parent
objects = {}
def ident(name): return hashlib.sha1(name.encode()).hexdigest()[:24].upper()
def add(label, **fields):
    key = ident(label)
    objects[key] = fields
    return key

def quote(value):
    if isinstance(value, dict): return '{\n' + '\n'.join(f'{quote(k)} = {quote(v)};' for k, v in value.items()) + '\n}'
    if isinstance(value, list): return '(' + ', '.join(quote(v) for v in value) + ')'
    return json.dumps(str(value))

file_ids = {}
for folder in ('Shared', 'Mac', 'iPad'):
    for path in sorted((ROOT / folder).glob('*')):
        if path.suffix not in ('.swift', '.m', '.h', '.xcassets'): continue
        relative = str(path.relative_to(ROOT))
        kind = {'.swift':'sourcecode.swift', '.m':'sourcecode.c.objc', '.h':'sourcecode.c.h', '.xcassets':'folder.assetcatalog'}[path.suffix]
        file_ids[relative] = add('file:' + relative, isa='PBXFileReference', lastKnownFileType=kind, path=relative, sourceTree='<group>')
license_id = add('file:LICENSE', isa='PBXFileReference', lastKnownFileType='text', path='LICENSE', sourceTree='<group>')
products = []
targets = []
for platform, name, bundle in [('Mac', 'SideLink', 'app.sidelink.mac'), ('iPad', 'SideLinkReceiver', 'app.sidelink.receiver')]:
    files = [p for p in file_ids if p.endswith(('.swift', '.m')) and (p.startswith(platform + '/') or p.startswith('Shared/'))]
    if platform == 'Mac': files.remove('Shared/VideoRenderer.swift')
    buildfiles = [add(name + ':build:' + p, isa='PBXBuildFile', fileRef=file_ids[p]) for p in files]
    sources = add(name + ':sources', isa='PBXSourcesBuildPhase', buildActionMask='2147483647', files=buildfiles, runOnlyForDeploymentPostprocessing='0')
    frameworks = add(name + ':frameworks', isa='PBXFrameworksBuildPhase', buildActionMask='2147483647', files=[], runOnlyForDeploymentPostprocessing='0')
    resourcefiles = [add(name + ':resource:' + p, isa='PBXBuildFile', fileRef=file_ids[p]) for p in file_ids if p.startswith(platform + '/') and p.endswith('.xcassets')]
    resourcefiles.append(add(name + ':resource:LICENSE', isa='PBXBuildFile', fileRef=license_id))
    resources = add(name + ':resources', isa='PBXResourcesBuildPhase', buildActionMask='2147483647', files=resourcefiles, runOnlyForDeploymentPostprocessing='0')
    product = add(name + ':product', isa='PBXFileReference', explicitFileType='wrapper.application', includeInIndex='0', path=name + '.app', sourceTree='BUILT_PRODUCTS_DIR')
    products.append(product)
    settings = dict(ASSETCATALOG_COMPILER_APPICON_NAME='AppIcon', PRODUCT_NAME=name, PRODUCT_BUNDLE_IDENTIFIER=bundle, SWIFT_VERSION='5.0', CLANG_ENABLE_MODULES='YES', CLANG_ENABLE_OBJC_ARC='YES', CODE_SIGN_STYLE='Automatic', GENERATE_INFOPLIST_FILE='NO', INFOPLIST_FILE=platform + '/Info.plist', MARKETING_VERSION='0.1.0', CURRENT_PROJECT_VERSION='1', ENABLE_USER_SCRIPT_SANDBOXING='YES', ENABLE_HARDENED_RUNTIME='YES')
    if platform == 'Mac':
        settings.update(SDKROOT='macosx', MACOSX_DEPLOYMENT_TARGET='12.3', SWIFT_OBJC_BRIDGING_HEADER='Mac/VirtualDisplay.h', COMBINE_HIDPI_IMAGES='YES', LD_RUNPATH_SEARCH_PATHS=['$(inherited)', '@executable_path/../Frameworks'])
    else:
        settings.update(SDKROOT='iphoneos', IPHONEOS_DEPLOYMENT_TARGET='15.0', TARGETED_DEVICE_FAMILY='2', SUPPORTS_MACCATALYST='NO', LD_RUNPATH_SEARCH_PATHS=['$(inherited)', '@executable_path/Frameworks'])
    configs = []
    for config in ['Debug', 'Release']:
        build = settings.copy()
        build.update(SWIFT_OPTIMIZATION_LEVEL='-Onone' if config == 'Debug' else '-O', DEBUG_INFORMATION_FORMAT='dwarf' if config == 'Debug' else 'dwarf-with-dsym')
        if config == 'Debug': build['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = 'DEBUG'
        configs.append(add(name + ':' + config, isa='XCBuildConfiguration', buildSettings=build, name=config))
    configlist = add(name + ':configs', isa='XCConfigurationList', buildConfigurations=configs, defaultConfigurationIsVisible='0', defaultConfigurationName='Release')
    target = add(name + ':target', isa='PBXNativeTarget', buildConfigurationList=configlist, buildPhases=[sources, frameworks, resources], buildRules=[], dependencies=[], name=name, productName=name, productReference=product, productType='com.apple.product-type.application')
    targets.append(target)
    scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2700" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="{name}.app" BlueprintName="{name}" ReferencedContainer="container:SideLink.xcodeproj"/></BuildActionEntry></BuildActionEntries></BuildAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="{name}.app" BlueprintName="{name}" ReferencedContainer="container:SideLink.xcodeproj"/></BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="{name}.app" BlueprintName="{name}" ReferencedContainer="container:SideLink.xcodeproj"/></BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>'''
    (ROOT / 'SideLink.xcodeproj/xcshareddata/xcschemes' / (name + '.xcscheme')).write_text(scheme)

product_group = add('products', isa='PBXGroup', children=products, name='Products', sourceTree='<group>')
groups = []
for folder in ('Shared', 'Mac', 'iPad'):
    groups.append(add('group:' + folder, isa='PBXGroup', children=[v for p,v in file_ids.items() if p.startswith(folder + '/')], name=folder, sourceTree='<group>'))
root_group = add('root-group', isa='PBXGroup', children=groups + [license_id, product_group], sourceTree='<group>')
project_configs = [add('project:' + c, isa='XCBuildConfiguration', buildSettings={'ALWAYS_SEARCH_USER_PATHS':'NO', 'CLANG_ENABLE_MODULES':'YES', 'GCC_C_LANGUAGE_STANDARD':'gnu17', 'CLANG_WARN_DOCUMENTATION_COMMENTS':'YES', 'GCC_WARN_64_TO_32_BIT_CONVERSION':'YES'}, name=c) for c in ['Debug','Release']]
project_list = add('project:configs', isa='XCConfigurationList', buildConfigurations=project_configs, defaultConfigurationIsVisible='0', defaultConfigurationName='Release')
project = add('project', isa='PBXProject', attributes={'LastUpgradeCheck':'2700', 'BuildIndependentTargetsInParallel':'YES'}, buildConfigurationList=project_list, compatibilityVersion='Xcode 14.0', developmentRegion='en', hasScannedForEncodings='0', knownRegions=['en','Base'], mainGroup=root_group, productRefGroup=product_group, projectDirPath='', projectRoot='', targets=targets)
(ROOT / 'SideLink.xcodeproj/project.pbxproj').write_text('// !$*UTF8*$!\n' + quote(dict(archiveVersion='1', classes={}, objectVersion='56', objects=objects, rootObject=project)) + '\n')
for platform, name in [('Mac','SideLink'),('iPad','SideLink Receiver')]:
    info = dict(CFBundleDevelopmentRegion='en', CFBundleExecutable='$(EXECUTABLE_NAME)', CFBundleIdentifier='$(PRODUCT_BUNDLE_IDENTIFIER)', CFBundleInfoDictionaryVersion='6.0', CFBundleName=name, CFBundleDisplayName=name, CFBundlePackageType='APPL', CFBundleShortVersionString='$(MARKETING_VERSION)', CFBundleVersion='$(CURRENT_PROJECT_VERSION)', NSLocalNetworkUsageDescription='Connect directly to your paired device to extend your Mac desktop.', NSBonjourServices=['_sidelink._tcp'])
    if platform == 'Mac': info.update(LSMinimumSystemVersion='$(MACOSX_DEPLOYMENT_TARGET)', NSHighResolutionCapable=True, NSScreenCaptureUsageDescription='Stream only the SideLink extended display to your paired iPad.', NSPrincipalClass='NSApplication')
    else: info.update(UILaunchScreen={}, UIRequiresFullScreen=True, UISupportedInterfaceOrientations=['UIInterfaceOrientationLandscapeLeft','UIInterfaceOrientationLandscapeRight'], UIApplicationSceneManifest={'UIApplicationSupportsMultipleScenes':False}, UIApplicationSupportsIndirectInputEvents=True)
    with (ROOT / platform / 'Info.plist').open('wb') as f: plistlib.dump(info, f)
print('Generated SideLink.xcodeproj with Mac and iPad schemes.')
