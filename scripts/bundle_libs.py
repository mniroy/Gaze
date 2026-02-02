#!/usr/bin/env python3
import os
import shutil
import subprocess
import sys
from pathlib import Path

# Configuration
APP_BUNDLE_PATH = "Gaze.app"
CONTENTS_DIR = os.path.join(APP_BUNDLE_PATH, "Contents")
MACOS_DIR = os.path.join(CONTENTS_DIR, "MacOS")
FRAMEWORKS_DIR = os.path.join(CONTENTS_DIR, "Frameworks")
RESOURCES_DIR = os.path.join(CONTENTS_DIR, "Resources")

# Common Homebrew paths to search
SEARCH_PATHS = [
    "/opt/homebrew/bin",
    "/usr/local/bin"
]

def find_binary(name):
    # Check PATH first
    path = shutil.which(name)
    if path:
        return path
    # Check homebrew paths
    for p in SEARCH_PATHS:
        f = os.path.join(p, name)
        if os.path.exists(f):
            return f
    return None

def find_scrcpy_server(scrcpy_bin_path):
    # Try to deduce server path from bin path
    # e.g. /opt/homebrew/bin/scrcpy -> /opt/homebrew/share/scrcpy/scrcpy-server
    bin_path = Path(scrcpy_bin_path)
    # usually ../share/scrcpy/scrcpy-server
    server_path = bin_path.parent.parent / "share" / "scrcpy" / "scrcpy-server"
    if server_path.exists():
        return str(server_path)
    
    # Try versioned path if brew uses Cellar? 
    # But usually brew symlinks bin to .../bin and share to .../share so relative path works.
    
    # Check default install locations
    common_server_paths = [
        "/opt/homebrew/share/scrcpy/scrcpy-server",
        "/usr/local/share/scrcpy/scrcpy-server"
    ]
    for p in common_server_paths:
        if os.path.exists(p):
            return p
    return None

def get_dependencies(binary_path):
    # Run otool -L
    result = subprocess.run(["otool", "-L", binary_path], capture_output=True, text=True)
    lines = result.stdout.strip().split("\n")
    deps = []
    # Skip first line (it says "binary_path:")
    for line in lines[1:]:
        parts = line.strip().split()
        if not parts: continue
        path = parts[0]
        # Skip system libs
        if path.startswith("/usr/lib") or path.startswith("/System"):
            continue
        # Skip @rpath or internal ones if they manage themselves (but we might need to fix them)
        if path.startswith("@"):
             # Sometimes libs use @rpath/libfoo.dylib. We usually need to resolve this.
             # For simplicity, we ignore them or try to resolve if they are from brew.
             continue
        deps.append(path)
    return deps

def copy_and_patch(binary, target_dir, is_main_binary=False):
    dest = os.path.join(target_dir, os.path.basename(binary))
    if not os.path.exists(dest): # Avoid re-copying if already there? 
        # Actually always copy to be safe
        shutil.copy2(binary, dest)
        os.chmod(dest, 0o755)
    
    return dest

def fix_dylib_paths(target_file, copied_libs_map):
    # target_file: the binary or dylib we are patching
    # copied_libs_map: dict of {original_path: new_filename_in_frameworks}
    
    # Get current deps
    deps = get_dependencies(target_file)
    
    for dep in deps:
        if dep in copied_libs_map:
            new_path = "@executable_path/../Frameworks/" + copied_libs_map[dep]
            cmd = ["install_name_tool", "-change", dep, new_path, target_file]
            subprocess.run(cmd, check=True)
            
    # If it is a dylib, it might have an ID we should change?
    # Usually recommended: install_name_tool -id @rpath/libname.dylib target_file
    # But here we use absolute reference relative to executable.
    pass

def main():
    print("--- Bundling dependencies ---")
    
    if not os.path.exists(APP_BUNDLE_PATH):
        print(f"Error: {APP_BUNDLE_PATH} not found. Build the app first.")
        sys.exit(1)
        
    os.makedirs(FRAMEWORKS_DIR, exist_ok=True)
    os.makedirs(RESOURCES_DIR, exist_ok=True)
    
    # 1. Find Tools
    scrcpy_bin = find_binary("scrcpy")
    if not scrcpy_bin:
        print("Error: Could not find scrcpy in PATH or standard locations.")
        print("Please install it (brew install scrcpy) or provide paths.")
        sys.exit(1)
        
    adb_bin = find_binary("adb")
    if not adb_bin:
        print("Error: Could not find adb.")
        sys.exit(1)
        
    scrcpy_server = find_scrcpy_server(scrcpy_bin)
    if not scrcpy_server:
        print("Warning: Could not find scrcpy-server. bundled app might fail.")
    
    print(f"Found scrcpy: {scrcpy_bin}")
    print(f"Found adb: {adb_bin}")
    print(f"Found server: {scrcpy_server}")
    
    # 2. Copy Tools
    dest_scrcpy = copy_and_patch(scrcpy_bin, MACOS_DIR, is_main_binary=True)
    dest_adb = copy_and_patch(adb_bin, MACOS_DIR, is_main_binary=True)
    
    if scrcpy_server:
        shutil.copy2(scrcpy_server, RESOURCES_DIR)
        
    # 3. Resolve Dependencies Recursive
    # We maintain a queue of files to check for dependencies
    # and a set of bundled paths
    
    processed = set()
    queue = [dest_scrcpy] # We only care about scrcpy deps. adb is usually static or system linked.
    
    # Map original absolute path -> filename in Frameworks
    libs_map = {} 
    
    while queue:
        current_file = queue.pop(0)
        if current_file in processed:
            continue
        processed.add(current_file)
        
        deps = get_dependencies(current_file)
        for dep in deps:
            if dep not in libs_map:
                # It is a new library to bundle
                if not os.path.exists(dep):
                    print(f"Warning: Dependency {dep} not found. Skipping.")
                    continue
                
                print(f"Bundling {dep}...")
                shutil.copy2(dep, FRAMEWORKS_DIR)
                lib_name = os.path.basename(dep)
                dest_lib = os.path.join(FRAMEWORKS_DIR, lib_name)
                os.chmod(dest_lib, 0o755)
                
                libs_map[dep] = lib_name
                queue.append(dest_lib)
    
    # 4. Patch everything
    print("Patching binaries and libraries...")
    # Patch main binaries
    fix_dylib_paths(dest_scrcpy, libs_map)
    # adb usually doesn't need patching if from platform-tools, but check?
    # fix_dylib_paths(dest_adb, libs_map) 
    
    # Patch all frameworks
    for lib_path in libs_map.values():
        full_path = os.path.join(FRAMEWORKS_DIR, lib_path)
        fix_dylib_paths(full_path, libs_map)
        
        # Also fix the ID
        new_id = f"@executable_path/../Frameworks/{lib_path}"
        subprocess.run(["install_name_tool", "-id", new_id, full_path], check=True)

    print("--- Bundling Complete ---")

if __name__ == "__main__":
    main()
