#!/usr/bin/env python3
"""
生成标准 BaroMobile.xcodeproj（包含 BaroMobile App、BaroMobileWidget 扩展与 BaroMobileTests 单元测试）。
零外部依赖（不依赖 xcodegen / CocoaPods），确保 Xcode 与 xcodebuild 原生打开与编译。
"""
import hashlib
import os
import re


SAFE_SWIFT_NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.-]*\.swift$")


def oid(seed: str) -> str:
    return hashlib.sha1(seed.encode("utf-8")).hexdigest()[:24].upper()


def plist_quote(value: str) -> str:
    escaped = value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    return f'"{escaped}"'


def collect_swift_files(root_dir: str, rel_subdir: str):
    target_dir = os.path.join(root_dir, rel_subdir)
    files = []
    for dirpath, _, filenames in os.walk(target_dir):
        for fn in sorted(filenames):
            if fn.endswith(".swift"):
                if not SAFE_SWIFT_NAME_RE.match(fn):
                    raise ValueError(f"Unsafe Swift filename rejected: {fn!r}")
                full = os.path.join(dirpath, fn)
                rel = os.path.relpath(full, root_dir).replace(os.sep, "/")
                files.append(rel)
    return sorted(files)


def main() -> None:
    mobile_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    proj_dir = os.path.join(mobile_root, "BaroMobile.xcodeproj")
    scheme_dir = os.path.join(proj_dir, "xcshareddata", "xcschemes")
    os.makedirs(scheme_dir, exist_ok=True)

    shared_swift = collect_swift_files(mobile_root, "Shared")
    app_swift = collect_swift_files(mobile_root, "App")
    widget_swift = collect_swift_files(mobile_root, "Widget")
    test_files = ["Tests/BaroMobileTests.swift"]

    # 定义所有文件引用
    all_paths = (
        shared_swift
        + app_swift
        + widget_swift
        + test_files
        + [
            "Shared/PrivacyInfo.xcprivacy",
            "App/Assets.xcassets",
            "App/Info.plist",
            "Widget/Info.plist",
        ]
    )

    file_refs = {}
    for p in all_paths:
        file_refs[p] = oid("FILEREF:" + p)

    # 产物引用
    app_product_id = oid("PRODUCT:BaroMobile.app")
    widget_product_id = oid("PRODUCT:BaroMobileWidget.appex")
    test_product_id = oid("PRODUCT:BaroMobileTests.xctest")

    # BuildFile IDs
    app_compile_bfs = [(oid("BF:APP:" + p), file_refs[p], p) for p in (shared_swift + app_swift)]
    widget_compile_bfs = [(oid("BF:WIDGET:" + p), file_refs[p], p) for p in (shared_swift + widget_swift)]
    test_compile_bfs = [(oid("BF:TEST:" + p), file_refs[p], p) for p in test_files]
    app_assets_bf = oid("BF:APP:Assets.xcassets")
    app_privacy_bf = oid("BF:APP:PrivacyInfo.xcprivacy")
    widget_privacy_bf = oid("BF:WIDGET:PrivacyInfo.xcprivacy")
    embed_widget_bf = oid("BF:EMBED:BaroMobileWidget.appex")

    # 系统 Frameworks
    sys_frameworks = {
        "SwiftUI": "System/Library/Frameworks/SwiftUI.framework",
        "UIKit": "System/Library/Frameworks/UIKit.framework",
        "Metal": "System/Library/Frameworks/Metal.framework",
        "Network": "System/Library/Frameworks/Network.framework",
        "WidgetKit": "System/Library/Frameworks/WidgetKit.framework",
        "CoreMotion": "System/Library/Frameworks/CoreMotion.framework",
        "CoreTelephony": "System/Library/Frameworks/CoreTelephony.framework",
        "CoreMedia": "System/Library/Frameworks/CoreMedia.framework",
        "AVFoundation": "System/Library/Frameworks/AVFoundation.framework",
        "VideoToolbox": "System/Library/Frameworks/VideoToolbox.framework",
        "GameController": "System/Library/Frameworks/GameController.framework",
        "QuartzCore": "System/Library/Frameworks/QuartzCore.framework",
        "ActivityKit": "System/Library/Frameworks/ActivityKit.framework",
        "AppIntents": "System/Library/Frameworks/AppIntents.framework",
    }
    fw_refs = {k: oid("FWREF:" + k) for k in sys_frameworks}
    app_fw_bfs = [
        (oid("BF:APPFW:" + k), fw_refs[k], k)
        for k in (
            "SwiftUI",
            "UIKit",
            "Metal",
            "Network",
            "WidgetKit",
            "CoreMotion",
            "CoreTelephony",
            "CoreMedia",
            "AVFoundation",
            "VideoToolbox",
            "GameController",
            "QuartzCore",
            "ActivityKit",
        )
    ]
    widget_fw_bfs = [
        (oid("BF:WIDGETFW:" + k), fw_refs[k], k)
        for k in ("WidgetKit", "SwiftUI", "Metal", "Network", "ActivityKit", "AppIntents")
    ]

    # Groups
    main_group_id = oid("GROUP:MAIN")
    products_group_id = oid("GROUP:PRODUCTS")
    frameworks_group_id = oid("GROUP:FRAMEWORKS")
    shared_group_id = oid("GROUP:Shared")
    app_group_id = oid("GROUP:App")
    widget_group_id = oid("GROUP:Widget")
    tests_group_id = oid("GROUP:Tests")

    # Targets & Phases
    project_id = oid("PROJECT:BaroMobile")
    app_target_id = oid("TARGET:BaroMobile")
    widget_target_id = oid("TARGET:BaroMobileWidget")
    test_target_id = oid("TARGET:BaroMobileTests")

    app_sources_phase = oid("PHASE:APP:SOURCES")
    app_frameworks_phase = oid("PHASE:APP:FRAMEWORKS")
    app_resources_phase = oid("PHASE:APP:RESOURCES")
    app_embed_phase = oid("PHASE:APP:EMBED")

    widget_sources_phase = oid("PHASE:WIDGET:SOURCES")
    widget_frameworks_phase = oid("PHASE:WIDGET:FRAMEWORKS")
    widget_resources_phase = oid("PHASE:WIDGET:RESOURCES")

    test_sources_phase = oid("PHASE:TEST:SOURCES")
    test_frameworks_phase = oid("PHASE:TEST:FRAMEWORKS")

    # Dependencies
    widget_proxy_id = oid("PROXY:WIDGET")
    widget_dep_id = oid("DEP:WIDGET")
    app_proxy_id = oid("PROXY:APP")
    app_dep_id = oid("DEP:APP")

    # Config Lists & Configs
    proj_cfg_list = oid("CFGLIST:PROJECT")
    proj_debug = oid("CFG:PROJECT:Debug")
    proj_release = oid("CFG:PROJECT:Release")

    app_cfg_list = oid("CFGLIST:APP")
    app_debug = oid("CFG:APP:Debug")
    app_release = oid("CFG:APP:Release")

    widget_cfg_list = oid("CFGLIST:WIDGET")
    widget_debug = oid("CFG:WIDGET:Debug")
    widget_release = oid("CFG:WIDGET:Release")

    test_cfg_list = oid("CFGLIST:TEST")
    test_debug = oid("CFG:TEST:Debug")
    test_release = oid("CFG:TEST:Release")

    lines = [
        "// !$*UTF8*$!",
        "{",
        "\tarchiveVersion = 1;",
        "\tclasses = {",
        "\t};",
        "\tobjectVersion = 56;",
        "\tobjects = {",
        "",
        "/* Begin PBXBuildFile section */",
    ]

    for bf_id, fref_id, path in app_compile_bfs:
        lines.append(f"\t\t{bf_id} /* {os.path.basename(path)} in Sources */ = {{isa = PBXBuildFile; fileRef = {fref_id} /* {path} */; }};")
    for bf_id, fref_id, path in widget_compile_bfs:
        lines.append(f"\t\t{bf_id} /* {os.path.basename(path)} in Sources */ = {{isa = PBXBuildFile; fileRef = {fref_id} /* {path} */; }};")
    for bf_id, fref_id, path in test_compile_bfs:
        lines.append(f"\t\t{bf_id} /* {os.path.basename(path)} in Sources */ = {{isa = PBXBuildFile; fileRef = {fref_id} /* {path} */; }};")

    lines.append(f"\t\t{app_assets_bf} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {file_refs['App/Assets.xcassets']} /* Assets.xcassets */; }};")
    lines.append(f"\t\t{app_privacy_bf} /* PrivacyInfo.xcprivacy in Resources */ = {{isa = PBXBuildFile; fileRef = {file_refs['Shared/PrivacyInfo.xcprivacy']} /* PrivacyInfo.xcprivacy */; }};")
    lines.append(f"\t\t{widget_privacy_bf} /* PrivacyInfo.xcprivacy in Resources */ = {{isa = PBXBuildFile; fileRef = {file_refs['Shared/PrivacyInfo.xcprivacy']} /* PrivacyInfo.xcprivacy */; }};")
    lines.append(f"\t\t{embed_widget_bf} /* BaroMobileWidget.appex in Embed Foundation Extensions */ = {{isa = PBXBuildFile; fileRef = {widget_product_id} /* BaroMobileWidget.appex */; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};")

    for bf_id, fref_id, name in app_fw_bfs:
        lines.append(f"\t\t{bf_id} /* {name}.framework in Frameworks */ = {{isa = PBXBuildFile; fileRef = {fref_id} /* {name}.framework */; }};")
    for bf_id, fref_id, name in widget_fw_bfs:
        lines.append(f"\t\t{bf_id} /* {name}.framework in Frameworks */ = {{isa = PBXBuildFile; fileRef = {fref_id} /* {name}.framework */; }};")

    lines.extend([
        "/* End PBXBuildFile section */",
        "",
        "/* Begin PBXContainerItemProxy section */",
        f"\t\t{widget_proxy_id} /* PBXContainerItemProxy */ = {{",
        "\t\t\tisa = PBXContainerItemProxy;",
        f"\t\t\tcontainerPortal = {project_id} /* Project object */;",
        "\t\t\tproxyType = 1;",
        f"\t\t\tremoteGlobalIDString = {widget_target_id};",
        "\t\t\tremoteInfo = BaroMobileWidget;",
        "\t\t};",
        f"\t\t{app_proxy_id} /* PBXContainerItemProxy */ = {{",
        "\t\t\tisa = PBXContainerItemProxy;",
        f"\t\t\tcontainerPortal = {project_id} /* Project object */;",
        "\t\t\tproxyType = 1;",
        f"\t\t\tremoteGlobalIDString = {app_target_id};",
        "\t\t\tremoteInfo = BaroMobile;",
        "\t\t};",
        "/* End PBXContainerItemProxy section */",
        "",
        "/* Begin PBXCopyFilesBuildPhase section */",
        f"\t\t{app_embed_phase} /* Embed Foundation Extensions */ = {{",
        "\t\t\tisa = PBXCopyFilesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        '\t\t\tdstPath = "";',
        "\t\t\tdstSubfolderSpec = 13;",
        "\t\t\tfiles = (",
        f"\t\t\t\t{embed_widget_bf} /* BaroMobileWidget.appex in Embed Foundation Extensions */,",
        "\t\t\t);",
        '\t\t\tname = "Embed Foundation Extensions";',
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXCopyFilesBuildPhase section */",
        "",
        "/* Begin PBXFileReference section */",
        f"\t\t{app_product_id} /* BaroMobile.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = BaroMobile.app; sourceTree = BUILT_PRODUCTS_DIR; }};",
        f"\t\t{widget_product_id} /* BaroMobileWidget.appex */ = {{isa = PBXFileReference; explicitFileType = \"wrapper.app-extension\"; includeInIndex = 0; path = BaroMobileWidget.appex; sourceTree = BUILT_PRODUCTS_DIR; }};",
        f"\t\t{test_product_id} /* BaroMobileTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = BaroMobileTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};",
    ])

    for p in all_paths:
        fref_id = file_refs[p]
        if p.endswith(".swift"):
            ftype = "sourcecode.swift"
        elif p.endswith(".xcassets"):
            ftype = "folder.assetcatalog"
        elif p.endswith(".plist") or p.endswith(".xcprivacy"):
            ftype = "text.plist.xml"
        else:
            ftype = "text"
        lines.append(
            f"\t\t{fref_id} /* {p} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; name = {plist_quote(os.path.basename(p))}; path = {plist_quote(p)}; sourceTree = \"<group>\"; }};"
        )

    for k, fw_path in sys_frameworks.items():
        lines.append(f"\t\t{fw_refs[k]} /* {k}.framework */ = {{isa = PBXFileReference; lastKnownFileType = wrapper.framework; name = {k}.framework; path = {fw_path}; sourceTree = SDKROOT; }};")

    lines.extend([
        "/* End PBXFileReference section */",
        "",
        "/* Begin PBXFrameworksBuildPhase section */",
        f"\t\t{app_frameworks_phase} /* Frameworks */ = {{",
        "\t\t\tisa = PBXFrameworksBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
    ])
    for bf_id, _, name in app_fw_bfs:
        lines.append(f"\t\t\t\t{bf_id} /* {name}.framework in Frameworks */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        f"\t\t{widget_frameworks_phase} /* Frameworks */ = {{",
        "\t\t\tisa = PBXFrameworksBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
    ])
    for bf_id, _, name in widget_fw_bfs:
        lines.append(f"\t\t\t\t{bf_id} /* {name}.framework in Frameworks */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        f"\t\t{test_frameworks_phase} /* Frameworks */ = {{",
        "\t\t\tisa = PBXFrameworksBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXFrameworksBuildPhase section */",
        "",
        "/* Begin PBXGroup section */",
        f"\t\t{main_group_id} = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        f"\t\t\t\t{shared_group_id} /* Shared */,",
        f"\t\t\t\t{app_group_id} /* App */,",
        f"\t\t\t\t{widget_group_id} /* Widget */,",
        f"\t\t\t\t{tests_group_id} /* Tests */,",
        f"\t\t\t\t{frameworks_group_id} /* Frameworks */,",
        f"\t\t\t\t{products_group_id} /* Products */,",
        "\t\t\t);",
        "\t\t\tsourceTree = \"<group>\";",
        "\t\t};",
        f"\t\t{shared_group_id} /* Shared */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
    ])
    for p in shared_swift + ["Shared/PrivacyInfo.xcprivacy"]:
        lines.append(f"\t\t\t\t{file_refs[p]} /* {p} */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\tname = Shared;",
        "\t\t\tsourceTree = \"<group>\";",
        "\t\t};",
        f"\t\t{app_group_id} /* App */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
    ])
    for p in app_swift + ["App/Assets.xcassets", "App/Info.plist"]:
        lines.append(f"\t\t\t\t{file_refs[p]} /* {p} */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\tname = App;",
        "\t\t\tsourceTree = \"<group>\";",
        "\t\t};",
        f"\t\t{widget_group_id} /* Widget */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
    ])
    for p in widget_swift + ["Widget/Info.plist"]:
        lines.append(f"\t\t\t\t{file_refs[p]} /* {p} */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\tname = Widget;",
        "\t\t\tsourceTree = \"<group>\";",
        "\t\t};",
        f"\t\t{tests_group_id} /* Tests */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
    ])
    for p in test_files:
        lines.append(f"\t\t\t\t{file_refs[p]} /* {p} */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\tname = Tests;",
        "\t\t\tsourceTree = \"<group>\";",
        "\t\t};",
        f"\t\t{frameworks_group_id} /* Frameworks */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
    ])
    for k in sys_frameworks:
        lines.append(f"\t\t\t\t{fw_refs[k]} /* {k}.framework */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\tname = Frameworks;",
        "\t\t\tsourceTree = \"<group>\";",
        "\t\t};",
        f"\t\t{products_group_id} /* Products */ = {{",
        "\t\t\tisa = PBXGroup;",
        "\t\t\tchildren = (",
        f"\t\t\t\t{app_product_id} /* BaroMobile.app */,",
        f"\t\t\t\t{widget_product_id} /* BaroMobileWidget.appex */,",
        f"\t\t\t\t{test_product_id} /* BaroMobileTests.xctest */,",
        "\t\t\t);",
        "\t\t\tname = Products;",
        "\t\t\tsourceTree = \"<group>\";",
        "\t\t};",
        "/* End PBXGroup section */",
        "",
        "/* Begin PBXNativeTarget section */",
        f"\t\t{app_target_id} /* BaroMobile */ = {{",
        "\t\t\tisa = PBXNativeTarget;",
        f"\t\t\tbuildConfigurationList = {app_cfg_list} /* Build configuration list for PBXNativeTarget \"BaroMobile\" */;",
        "\t\t\tbuildPhases = (",
        f"\t\t\t\t{app_sources_phase} /* Sources */,",
        f"\t\t\t\t{app_frameworks_phase} /* Frameworks */,",
        f"\t\t\t\t{app_resources_phase} /* Resources */,",
        f"\t\t\t\t{app_embed_phase} /* Embed Foundation Extensions */,",
        "\t\t\t);",
        "\t\t\tbuildRules = ();",
        "\t\t\tdependencies = (",
        f"\t\t\t\t{widget_dep_id} /* PBXTargetDependency */,",
        "\t\t\t);",
        "\t\t\tname = BaroMobile;",
        "\t\t\tproductName = BaroMobile;",
        f"\t\t\tproductReference = {app_product_id} /* BaroMobile.app */;",
        "\t\t\tproductType = \"com.apple.product-type.application\";",
        "\t\t};",
        f"\t\t{widget_target_id} /* BaroMobileWidget */ = {{",
        "\t\t\tisa = PBXNativeTarget;",
        f"\t\t\tbuildConfigurationList = {widget_cfg_list} /* Build configuration list for PBXNativeTarget \"BaroMobileWidget\" */;",
        "\t\t\tbuildPhases = (",
        f"\t\t\t\t{widget_sources_phase} /* Sources */,",
        f"\t\t\t\t{widget_frameworks_phase} /* Frameworks */,",
        f"\t\t\t\t{widget_resources_phase} /* Resources */,",
        "\t\t\t);",
        "\t\t\tbuildRules = ();",
        "\t\t\tdependencies = ();",
        "\t\t\tname = BaroMobileWidget;",
        "\t\t\tproductName = BaroMobileWidget;",
        f"\t\t\tproductReference = {widget_product_id} /* BaroMobileWidget.appex */;",
        "\t\t\tproductType = \"com.apple.product-type.app-extension\";",
        "\t\t};",
        f"\t\t{test_target_id} /* BaroMobileTests */ = {{",
        "\t\t\tisa = PBXNativeTarget;",
        f"\t\t\tbuildConfigurationList = {test_cfg_list} /* Build configuration list for PBXNativeTarget \"BaroMobileTests\" */;",
        "\t\t\tbuildPhases = (",
        f"\t\t\t\t{test_sources_phase} /* Sources */,",
        f"\t\t\t\t{test_frameworks_phase} /* Frameworks */,",
        "\t\t\t);",
        "\t\t\tbuildRules = ();",
        "\t\t\tdependencies = (",
        f"\t\t\t\t{app_dep_id} /* PBXTargetDependency */,",
        "\t\t\t);",
        "\t\t\tname = BaroMobileTests;",
        "\t\t\tproductName = BaroMobileTests;",
        f"\t\t\tproductReference = {test_product_id} /* BaroMobileTests.xctest */;",
        "\t\t\tproductType = \"com.apple.product-type.bundle.unit-test\";",
        "\t\t};",
        "/* End PBXNativeTarget section */",
        "",
        "/* Begin PBXProject section */",
        f"\t\t{project_id} /* Project object */ = {{",
        "\t\t\tisa = PBXProject;",
        "\t\t\tattributes = {",
        "\t\t\t\tBuildIndependentTargetsInParallel = 1;",
        "\t\t\t\tLastSwiftUpdateCheck = 1600;",
        "\t\t\t\tLastUpgradeCheck = 1600;",
        "\t\t\t\tTargetAttributes = {",
        f"\t\t\t\t\t{app_target_id} = {{ CreatedOnToolsVersion = 16.0; }};",
        f"\t\t\t\t\t{widget_target_id} = {{ CreatedOnToolsVersion = 16.0; }};",
        f"\t\t\t\t\t{test_target_id} = {{ CreatedOnToolsVersion = 16.0; TestTargetID = {app_target_id}; }};",
        "\t\t\t\t};",
        "\t\t\t};",
        f"\t\t\tbuildConfigurationList = {proj_cfg_list} /* Build configuration list for PBXProject \"BaroMobile\" */;",
        "\t\t\tcompatibilityVersion = \"Xcode 14.0\";",
        "\t\t\tdevelopmentRegion = \"zh-Hans\";",
        "\t\t\thasScannedForEncodings = 0;",
        "\t\t\tknownRegions = (en, \"zh-Hans\", Base);",
        f"\t\t\tmainGroup = {main_group_id};",
        f"\t\t\tproductRefGroup = {products_group_id} /* Products */;",
        "\t\t\tprojectDirPath = \"\";",
        "\t\t\tprojectRoot = \"\";",
        "\t\t\ttargets = (",
        f"\t\t\t\t{app_target_id} /* BaroMobile */,",
        f"\t\t\t\t{widget_target_id} /* BaroMobileWidget */,",
        f"\t\t\t\t{test_target_id} /* BaroMobileTests */,",
        "\t\t\t);",
        "\t\t};",
        "/* End PBXProject section */",
        "",
        "/* Begin PBXResourcesBuildPhase section */",
        f"\t\t{app_resources_phase} /* Resources */ = {{",
        "\t\t\tisa = PBXResourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        f"\t\t\t\t{app_assets_bf} /* Assets.xcassets in Resources */,",
        f"\t\t\t\t{app_privacy_bf} /* PrivacyInfo.xcprivacy in Resources */,",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        f"\t\t{widget_resources_phase} /* Resources */ = {{",
        "\t\t\tisa = PBXResourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
        f"\t\t\t\t{widget_privacy_bf} /* PrivacyInfo.xcprivacy in Resources */,",
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXResourcesBuildPhase section */",
        "",
        "/* Begin PBXSourcesBuildPhase section */",
        f"\t\t{app_sources_phase} /* Sources */ = {{",
        "\t\t\tisa = PBXSourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
    ])
    for bf_id, _, p in app_compile_bfs:
        lines.append(f"\t\t\t\t{bf_id} /* {os.path.basename(p)} in Sources */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        f"\t\t{widget_sources_phase} /* Sources */ = {{",
        "\t\t\tisa = PBXSourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
    ])
    for bf_id, _, p in widget_compile_bfs:
        lines.append(f"\t\t\t\t{bf_id} /* {os.path.basename(p)} in Sources */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        f"\t\t{test_sources_phase} /* Sources */ = {{",
        "\t\t\tisa = PBXSourcesBuildPhase;",
        "\t\t\tbuildActionMask = 2147483647;",
        "\t\t\tfiles = (",
    ])
    for bf_id, _, p in test_compile_bfs:
        lines.append(f"\t\t\t\t{bf_id} /* {os.path.basename(p)} in Sources */,")
    lines.extend([
        "\t\t\t);",
        "\t\t\trunOnlyForDeploymentPostprocessing = 0;",
        "\t\t};",
        "/* End PBXSourcesBuildPhase section */",
        "",
        "/* Begin PBXTargetDependency section */",
        f"\t\t{widget_dep_id} /* PBXTargetDependency */ = {{",
        "\t\t\tisa = PBXTargetDependency;",
        f"\t\t\ttarget = {widget_target_id} /* BaroMobileWidget */;",
        f"\t\t\ttargetProxy = {widget_proxy_id} /* PBXContainerItemProxy */;",
        "\t\t};",
        f"\t\t{app_dep_id} /* PBXTargetDependency */ = {{",
        "\t\t\tisa = PBXTargetDependency;",
        f"\t\t\ttarget = {app_target_id} /* BaroMobile */;",
        f"\t\t\ttargetProxy = {app_proxy_id} /* PBXContainerItemProxy */;",
        "\t\t};",
        "/* End PBXTargetDependency section */",
        "",
        "/* Begin XCBuildConfiguration section */",
        f"\t\t{proj_debug} /* Debug */ = {{",
        "\t\t\tisa = XCBuildConfiguration;",
        "\t\t\tbuildSettings = {",
        "\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;",
        "\t\t\t\tCLANG_ENABLE_MODULES = YES;",
        "\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;",
        "\t\t\t\tENABLE_TESTABILITY = YES;",
        "\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 18.0;",
        "\t\t\t\tMTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;",
        "\t\t\t\tONLY_ACTIVE_ARCH = YES;",
        "\t\t\t\tSDKROOT = iphoneos;",
        "\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = \"DEBUG $(inherited)\";",
        "\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = \"-Onone\";",
        "\t\t\t\tSWIFT_VERSION = 6.0;",
        "\t\t\t\tTARGETED_DEVICE_FAMILY = \"1,2\";",
        "\t\t\t};",
        "\t\t\tname = Debug;",
        "\t\t};",
        f"\t\t{proj_release} /* Release */ = {{",
        "\t\t\tisa = XCBuildConfiguration;",
        "\t\t\tbuildSettings = {",
        "\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;",
        "\t\t\t\tCLANG_ENABLE_MODULES = YES;",
        "\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;",
        "\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 18.0;",
        "\t\t\t\tSDKROOT = iphoneos;",
        "\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;",
        "\t\t\t\tSWIFT_VERSION = 6.0;",
        "\t\t\t\tTARGETED_DEVICE_FAMILY = \"1,2\";",
        "\t\t\t};",
        "\t\t\tname = Release;",
        "\t\t};",
        f"\t\t{app_debug} /* Debug */ = {{",
        "\t\t\tisa = XCBuildConfiguration;",
        "\t\t\tbuildSettings = {",
        "\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;",
        "\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;",
        "\t\t\t\tCODE_SIGN_STYLE = Automatic;",
        "\t\t\t\tCURRENT_PROJECT_VERSION = 1;",
        "\t\t\t\tINFOPLIST_FILE = App/Info.plist;",
        "\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (\"$(inherited)\", \"@executable_path/Frameworks\");",
        "\t\t\t\tMARKETING_VERSION = 1.0.0;",
        "\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.baro.mobile;",
        "\t\t\t\tPRODUCT_NAME = \"$(TARGET_NAME)\";",
        "\t\t\t\tSUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";",
        "\t\t\t\tSUPPORTS_MACCATALYST = NO;",
        "\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;",
        "\t\t\t};",
        "\t\t\tname = Debug;",
        "\t\t};",
        f"\t\t{app_release} /* Release */ = {{",
        "\t\t\tisa = XCBuildConfiguration;",
        "\t\t\tbuildSettings = {",
        "\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;",
        "\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;",
        "\t\t\t\tCODE_SIGN_STYLE = Automatic;",
        "\t\t\t\tCURRENT_PROJECT_VERSION = 1;",
        "\t\t\t\tINFOPLIST_FILE = App/Info.plist;",
        "\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (\"$(inherited)\", \"@executable_path/Frameworks\");",
        "\t\t\t\tMARKETING_VERSION = 1.0.0;",
        "\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.baro.mobile;",
        "\t\t\t\tPRODUCT_NAME = \"$(TARGET_NAME)\";",
        "\t\t\t\tSUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";",
        "\t\t\t\tSUPPORTS_MACCATALYST = NO;",
        "\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;",
        "\t\t\t};",
        "\t\t\tname = Release;",
        "\t\t};",
        f"\t\t{widget_debug} /* Debug */ = {{",
        "\t\t\tisa = XCBuildConfiguration;",
        "\t\t\tbuildSettings = {",
        "\t\t\t\tAPPLICATION_EXTENSION_API_ONLY = YES;",
        "\t\t\t\tCODE_SIGN_STYLE = Automatic;",
        "\t\t\t\tCURRENT_PROJECT_VERSION = 1;",
        "\t\t\t\tINFOPLIST_FILE = Widget/Info.plist;",
        "\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (\"$(inherited)\", \"@executable_path/Frameworks\", \"@executable_path/../../Frameworks\");",
        "\t\t\t\tMARKETING_VERSION = 1.0.0;",
        "\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.baro.mobile.widget;",
        "\t\t\t\tPRODUCT_NAME = \"$(TARGET_NAME)\";",
        "\t\t\t\tSKIP_INSTALL = YES;",
        "\t\t\t\tSUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";",
        "\t\t\t};",
        "\t\t\tname = Debug;",
        "\t\t};",
        f"\t\t{widget_release} /* Release */ = {{",
        "\t\t\tisa = XCBuildConfiguration;",
        "\t\t\tbuildSettings = {",
        "\t\t\t\tAPPLICATION_EXTENSION_API_ONLY = YES;",
        "\t\t\t\tCODE_SIGN_STYLE = Automatic;",
        "\t\t\t\tCURRENT_PROJECT_VERSION = 1;",
        "\t\t\t\tINFOPLIST_FILE = Widget/Info.plist;",
        "\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (\"$(inherited)\", \"@executable_path/Frameworks\", \"@executable_path/../../Frameworks\");",
        "\t\t\t\tMARKETING_VERSION = 1.0.0;",
        "\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.baro.mobile.widget;",
        "\t\t\t\tPRODUCT_NAME = \"$(TARGET_NAME)\";",
        "\t\t\t\tSKIP_INSTALL = YES;",
        "\t\t\t\tSUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";",
        "\t\t\t};",
        "\t\t\tname = Release;",
        "\t\t};",
        f"\t\t{test_debug} /* Debug */ = {{",
        "\t\t\tisa = XCBuildConfiguration;",
        "\t\t\tbuildSettings = {",
        "\t\t\t\tBUNDLE_LOADER = \"$(TEST_HOST)\";",
        "\t\t\t\tCODE_SIGN_STYLE = Automatic;",
        "\t\t\t\tCURRENT_PROJECT_VERSION = 1;",
        "\t\t\t\tGENERATE_INFOPLIST_FILE = YES;",
        "\t\t\t\tMARKETING_VERSION = 1.0.0;",
        "\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.baro.mobile.tests;",
        "\t\t\t\tPRODUCT_NAME = \"$(TARGET_NAME)\";",
        "\t\t\t\tSUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";",
        "\t\t\t\tTEST_HOST = \"$(BUILT_PRODUCTS_DIR)/BaroMobile.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/BaroMobile\";",
        "\t\t\t};",
        "\t\t\tname = Debug;",
        "\t\t};",
        f"\t\t{test_release} /* Release */ = {{",
        "\t\t\tisa = XCBuildConfiguration;",
        "\t\t\tbuildSettings = {",
        "\t\t\t\tBUNDLE_LOADER = \"$(TEST_HOST)\";",
        "\t\t\t\tCODE_SIGN_STYLE = Automatic;",
        "\t\t\t\tCURRENT_PROJECT_VERSION = 1;",
        "\t\t\t\tGENERATE_INFOPLIST_FILE = YES;",
        "\t\t\t\tMARKETING_VERSION = 1.0.0;",
        "\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.baro.mobile.tests;",
        "\t\t\t\tPRODUCT_NAME = \"$(TARGET_NAME)\";",
        "\t\t\t\tSUPPORTED_PLATFORMS = \"iphoneos iphonesimulator\";",
        "\t\t\t\tTEST_HOST = \"$(BUILT_PRODUCTS_DIR)/BaroMobile.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/BaroMobile\";",
        "\t\t\t};",
        "\t\t\tname = Release;",
        "\t\t};",
        "/* End XCBuildConfiguration section */",
        "",
        "/* Begin XCConfigurationList section */",
        f"\t\t{proj_cfg_list} /* Build configuration list for PBXProject \"BaroMobile\" */ = {{",
        "\t\t\tisa = XCConfigurationList;",
        "\t\t\tbuildConfigurations = (",
        f"\t\t\t\t{proj_debug} /* Debug */,",
        f"\t\t\t\t{proj_release} /* Release */,",
        "\t\t\t);",
        "\t\t\tdefaultConfigurationIsVisible = 0;",
        "\t\t\tdefaultConfigurationName = Release;",
        "\t\t};",
        f"\t\t{app_cfg_list} /* Build configuration list for PBXNativeTarget \"BaroMobile\" */ = {{",
        "\t\t\tisa = XCConfigurationList;",
        "\t\t\tbuildConfigurations = (",
        f"\t\t\t\t{app_debug} /* Debug */,",
        f"\t\t\t\t{app_release} /* Release */,",
        "\t\t\t);",
        "\t\t\tdefaultConfigurationIsVisible = 0;",
        "\t\t\tdefaultConfigurationName = Release;",
        "\t\t};",
        f"\t\t{widget_cfg_list} /* Build configuration list for PBXNativeTarget \"BaroMobileWidget\" */ = {{",
        "\t\t\tisa = XCConfigurationList;",
        "\t\t\tbuildConfigurations = (",
        f"\t\t\t\t{widget_debug} /* Debug */,",
        f"\t\t\t\t{widget_release} /* Release */,",
        "\t\t\t);",
        "\t\t\tdefaultConfigurationIsVisible = 0;",
        "\t\t\tdefaultConfigurationName = Release;",
        "\t\t};",
        f"\t\t{test_cfg_list} /* Build configuration list for PBXNativeTarget \"BaroMobileTests\" */ = {{",
        "\t\t\tisa = XCConfigurationList;",
        "\t\t\tbuildConfigurations = (",
        f"\t\t\t\t{test_debug} /* Debug */,",
        f"\t\t\t\t{test_release} /* Release */,",
        "\t\t\t);",
        "\t\t\tdefaultConfigurationIsVisible = 0;",
        "\t\t\tdefaultConfigurationName = Release;",
        "\t\t};",
        "/* End XCConfigurationList section */",
        "\t};",
        f"\trootObject = {project_id} /* Project object */;",
        "}",
        "",
    ])

    pbxproj_path = os.path.join(proj_dir, "project.pbxproj")
    with open(pbxproj_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))

    scheme_xml = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{app_target_id}"
               BuildableName = "BaroMobile.app"
               BlueprintName = "BaroMobile"
               ReferencedContainer = "container:BaroMobile.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference
            skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{test_target_id}"
               BuildableName = "BaroMobileTests.xctest"
               BlueprintName = "BaroMobileTests"
               ReferencedContainer = "container:BaroMobile.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{app_target_id}"
            BuildableName = "BaroMobile.app"
            BlueprintName = "BaroMobile"
            ReferencedContainer = "container:BaroMobile.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
</Scheme>
"""
    scheme_path = os.path.join(scheme_dir, "BaroMobile.xcscheme")
    with open(scheme_path, "w", encoding="utf-8") as f:
        f.write(scheme_xml)

    print(f"Generated {pbxproj_path} and {scheme_path}")


if __name__ == "__main__":
    main()
