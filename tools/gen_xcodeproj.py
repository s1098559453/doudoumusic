#!/usr/bin/env python3
"""扫描源码树，生成 DouDouMusic.xcodeproj/project.pbxproj（单 App target，objectVersion 56）。"""
import hashlib
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APP = "DouDouMusic"
SRC = os.path.join(ROOT, APP)
PROJ = os.path.join(ROOT, APP + ".xcodeproj")
DEFAULT_BUNDLE_ID = "com.doudou.music"
DEPLOYMENT = "17.0"

try:
    VERSION = open(os.path.join(ROOT, "VERSION"), encoding="utf-8").read().strip() or "1.0.0"
except OSError:
    VERSION = "1.0.0"
BUILD_NUMBER = os.environ.get("BUILD_NUMBER", "1")


def uid(*parts):
    return hashlib.md5("|".join(parts).encode("utf-8")).hexdigest().upper()[:24]


PROJECT_ID = uid("project", APP)
MAIN_GROUP = uid("group", "__main__")
PRODUCTS_GROUP = uid("group", "__products__")
APP_GROUP = uid("group", "src")
APP_PRODUCT = uid("product", APP)
APP_SOURCES = uid("phase", "sources")
APP_FRAMEWORKS = uid("phase", "frameworks")
APP_RESOURCES = uid("phase", "resources")
APP_TARGET = uid("target", APP)
PROJ_CONFIG_LIST = uid("configlist", "project")
APP_CONFIG_LIST = uid("configlist", "app")
PROJ_DEBUG = uid("config", "project", "debug")
PROJ_RELEASE = uid("config", "project", "release")
APP_DEBUG = uid("config", "app", "debug")
APP_RELEASE = uid("config", "app", "release")


def file_type(rel):
    if rel.endswith(".swift"):
        return "sourcecode.swift"
    if rel.endswith(".xcassets"):
        return "folder.assetcatalog"
    if rel.endswith(".plist"):
        return "text.plist.xml"
    return "text"


def collect(base):
    files = []
    for dirpath, dirnames, filenames in os.walk(base):
        all_dirs = sorted(dirnames)
        for d in all_dirs:
            if d.endswith(".xcassets"):
                files.append(os.path.relpath(os.path.join(dirpath, d), base).replace("\\", "/"))
        dirnames[:] = sorted(d for d in all_dirs if not d.endswith(".xcassets"))
        for fn in sorted(filenames):
            if fn in (".DS_Store",):
                continue
            files.append(os.path.relpath(os.path.join(dirpath, fn), base).replace("\\", "/"))
    return sorted(set(files))


def build_tree(files):
    tree = {"": {"dirs": [], "files": []}}
    for rel in files:
        parent = os.path.dirname(rel)
        if parent:
            parts = parent.split("/")
            for i in range(len(parts)):
                d = "/".join(parts[: i + 1])
                if d not in tree:
                    tree[d] = {"dirs": [], "files": []}
                    up = "/".join(parts[:i])
                    if d not in tree[up]["dirs"]:
                        tree[up]["dirs"].append(d)
        tree[parent]["files"].append(rel)
    return tree


def main():
    app_files = collect(SRC)
    tree = build_tree(app_files)

    build_files = []
    file_refs = []
    group_blocks = []
    source_ids = []
    resource_ids = []

    def ref_id(rel):
        return uid("fileref", APP, rel)

    for rel in app_files:
        name = os.path.basename(rel)
        ft = file_type(rel)
        fid = ref_id(rel)
        file_refs.append(
            f"\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {ft}; path = \"{name}\"; sourceTree = \"<group>\"; }};"
        )

    for d, node in tree.items():
        gid = APP_GROUP if d == "" else uid("group", APP, d)
        children = []
        for sub in sorted(node["dirs"]):
            children.append(f"\t\t\t\t{uid('group', APP, sub)} /* {os.path.basename(sub)} */,")
        for rel in sorted(node["files"]):
            children.append(f"\t\t\t\t{ref_id(rel)} /* {os.path.basename(rel)} */,")
        path = APP if d == "" else os.path.basename(d)
        group_blocks.append(
            f"\t\t{gid} /* {os.path.basename(path)} */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
            + "\n".join(children)
            + "\n\t\t\t);\n\t\t\tpath = "
            + path
            + ";\n\t\t\tsourceTree = \"<group>\";\n\t\t};"
        )

    for rel in app_files:
        name = os.path.basename(rel)
        fid = ref_id(rel)
        if rel.endswith(".swift"):
            bid = uid("buildfile", APP, rel)
            build_files.append(f"\t\t{bid} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fid} /* {name} */; }};")
            source_ids.append(f"\t\t\t\t{bid} /* {name} in Sources */,")
        elif rel.endswith(".xcassets"):
            bid = uid("buildfile", APP, rel)
            build_files.append(f"\t\t{bid} /* {name} in Resources */ = {{isa = PBXBuildFile; fileRef = {fid} /* {name} */; }};")
            resource_ids.append(f"\t\t\t\t{bid} /* {name} in Resources */,")

    common = f"""				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ANALYZER_NONNULL = YES;
				CLANG_CXX_LANGUAGE_STANDARD = "gnu++20";
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				CLANG_ENABLE_OBJC_WEAK = YES;
				CLANG_WARN_BLOCK_CAPTURE_AUTORELEASING = YES;
				CLANG_WARN_BOOL_CONVERSION = YES;
				CLANG_WARN_COMMA = YES;
				CLANG_WARN_CONSTANT_CONVERSION = YES;
				CLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS = YES;
				CLANG_WARN_DIRECT_OBJC_ISA_USAGE = YES_ERROR;
				CLANG_WARN_DOCUMENTATION_COMMENTS = YES;
				CLANG_WARN_EMPTY_BODY = YES;
				CLANG_WARN_ENUM_CONVERSION = YES;
				CLANG_WARN_INFINITE_RECURSION = YES;
				CLANG_WARN_INT_CONVERSION = YES;
				CLANG_WARN_NON_LITERAL_NULL_CONVERSION = YES;
				CLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF = YES;
				CLANG_WARN_OBJC_LITERAL_CONVERSION = YES;
				CLANG_WARN_OBJC_ROOT_CLASS = YES_ERROR;
				CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER = YES;
				CLANG_WARN_RANGE_LOOP_ANALYSIS = YES;
				CLANG_WARN_STRICT_PROTOTYPES = YES;
				CLANG_WARN_SUSPICIOUS_MOVE = YES;
				CLANG_WARN_UNGUARDED_AVAILABILITY = YES_AGGRESSIVE;
				CLANG_WARN_UNREACHABLE_CODE = YES;
				CLANG_WARN__DUPLICATE_METHOD_MATCH = YES;
				COPY_PHASE_STRIP = NO;
				DOUDOU_BUNDLE_ID = {DEFAULT_BUNDLE_ID};
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				GCC_NO_COMMON_BLOCKS = YES;
				GCC_WARN_64_TO_32_BIT_CONVERSION = YES;
				GCC_WARN_ABOUT_RETURN_TYPE = YES_ERROR;
				GCC_WARN_UNDECLARED_SELECTOR = YES;
				GCC_WARN_UNINITIALIZED_AUTOS = YES_AGGRESSIVE;
				GCC_WARN_UNUSED_FUNCTION = YES;
				GCC_WARN_UNUSED_VARIABLE = YES;
				IPHONEOS_DEPLOYMENT_TARGET = {DEPLOYMENT};
				LOCALIZATION_PREFERS_STRING_CATALOGS = YES;
				MTL_FAST_MATH = YES;
				SDKROOT = iphoneos;
				SWIFT_VERSION = 5.0;"""

    setting = f"""				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				CODE_SIGN_STYLE = Automatic;
				CODE_SIGN_ENTITLEMENTS = {APP}/DouDouMusic.entitlements;
				CURRENT_PROJECT_VERSION = {BUILD_NUMBER};
				DEVELOPMENT_TEAM = "";
				ENABLE_PREVIEWS = YES;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = {APP}/Info.plist;
				IPHONEOS_DEPLOYMENT_TARGET = {DEPLOYMENT};
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = {VERSION};
				PRODUCT_BUNDLE_IDENTIFIER = "$(DOUDOU_BUNDLE_ID)";
				PRODUCT_NAME = "$(TARGET_NAME)";
				SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_STRICT_CONCURRENCY = minimal;
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = 1;"""

    pbx = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_files)}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
		{APP_PRODUCT} /* {APP}.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = {APP}.app; sourceTree = BUILT_PRODUCTS_DIR; }};
{chr(10).join(file_refs)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
		{APP_FRAMEWORKS} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{MAIN_GROUP} = {{
			isa = PBXGroup;
			children = (
				{APP_GROUP} /* {APP} */,
				{PRODUCTS_GROUP} /* Products */,
			);
			sourceTree = "<group>";
		}};
		{PRODUCTS_GROUP} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{APP_PRODUCT} /* {APP}.app */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
{chr(10).join(group_blocks)}
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{APP_TARGET} /* {APP} */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {APP_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "{APP}" */;
			buildPhases = (
				{APP_SOURCES} /* Sources */,
				{APP_FRAMEWORKS} /* Frameworks */,
				{APP_RESOURCES} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = {APP};
			productName = {APP};
			productReference = {APP_PRODUCT} /* {APP}.app */;
			productType = "com.apple.product-type.application";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{PROJECT_ID} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 2600;
				LastUpgradeCheck = 2600;
				TargetAttributes = {{
					{APP_TARGET} = {{
						CreatedOnToolsVersion = 26.0;
					}};
				}};
			}};
			buildConfigurationList = {PROJ_CONFIG_LIST} /* Build configuration list for PBXProject "{APP}" */;
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = "zh-Hans";
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
				"zh-Hans",
			);
			mainGroup = {MAIN_GROUP};
			productRefGroup = {PRODUCTS_GROUP} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{APP_TARGET} /* {APP} */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{APP_RESOURCES} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{chr(10).join(resource_ids)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{APP_SOURCES} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{chr(10).join(source_ids)}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
		{PROJ_DEBUG} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
{common}
				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_TESTABILITY = YES;
				GCC_DYNAMIC_NO_PIC = NO;
				GCC_OPTIMIZATION_LEVEL = 0;
				GCC_PREPROCESSOR_DEFINITIONS = (
					"DEBUG=1",
					"$(inherited)",
				);
				ONLY_ACTIVE_ARCH = YES;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
			}};
			name = Debug;
		}};
		{PROJ_RELEASE} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
{common}
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				ENABLE_NS_ASSERTIONS = NO;
				SWIFT_COMPILATION_MODE = wholemodule;
				SWIFT_OPTIMIZATION_LEVEL = "-O";
				VALIDATE_PRODUCT = YES;
			}};
			name = Release;
		}};
		{APP_DEBUG} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
{setting}
			}};
			name = Debug;
		}};
		{APP_RELEASE} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
{setting}
			}};
			name = Release;
		}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{PROJ_CONFIG_LIST} /* Build configuration list for PBXProject "{APP}" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{PROJ_DEBUG} /* Debug */,
				{PROJ_RELEASE} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{APP_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "{APP}" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{APP_DEBUG} /* Debug */,
				{APP_RELEASE} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */
	}};
	rootObject = {PROJECT_ID} /* Project object */;
}}
"""
    os.makedirs(os.path.join(PROJ, "xcshareddata", "xcschemes"), exist_ok=True)
    with open(os.path.join(PROJ, "project.pbxproj"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write(pbx)

    scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "2600"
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
               BlueprintIdentifier = "{APP_TARGET}"
               BuildableName = "{APP}.app"
               BlueprintName = "{APP}"
               ReferencedContainer = "container:{APP}.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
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
            BlueprintIdentifier = "{APP_TARGET}"
            BuildableName = "{APP}.app"
            BlueprintName = "{APP}"
            ReferencedContainer = "container:{APP}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{APP_TARGET}"
            BuildableName = "{APP}.app"
            BlueprintName = "{APP}"
            ReferencedContainer = "container:{APP}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
    with open(os.path.join(PROJ, "xcshareddata", "xcschemes", f"{APP}.xcscheme"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write(scheme)

    ws_dir = os.path.join(PROJ, "project.xcworkspace")
    os.makedirs(ws_dir, exist_ok=True)
    with open(os.path.join(ws_dir, "contents.xcworkspacedata"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write('<?xml version="1.0" encoding="UTF-8"?>\n<Workspace version="1.0">\n   <FileRef location="self:"></FileRef>\n</Workspace>\n')

    print(f"pbxproj -> {os.path.join(PROJ, 'project.pbxproj')}")
    print(f"version={VERSION} app_files={len(app_files)} sources={len(source_ids)} resources={len(resource_ids)}")


if __name__ == "__main__":
    main()
