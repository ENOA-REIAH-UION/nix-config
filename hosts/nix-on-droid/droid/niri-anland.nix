{ pkgs, ... }:

let
  inherit (pkgs)
    lib
    stdenvNoCC
    rustPlatform
    fetchFromGitHub
    fetchurl
    cmake
    pkg-config
    patch
    makeWrapper
    llvmPackages
    libdrm
    libinput
    seatd
    libdisplay-info
    libxkbcommon
    mesa
    libglvnd
    wayland
    wayland-protocols
    pango
    cairo
    pixman
    pipewire
    systemd
    fetchFromGitLab
    xwayland
    xwayland-satellite
    ;

  # ------------------------------------------------------------
  # Sources
  # ------------------------------------------------------------

  anlandSrc = builtins.fetchGit {
    url = "https://github.com/SuperTurtleDev/anland.git";
    rev = "457a396b8ecb615e82978eb2081cb77a71b6037d";
  };

  niriSrc = builtins.fetchGit {
    url = "https://github.com/niri-wm/niri.git";
    rev = "8ed0da44d974c32c6877d2f4630c314da0717ecb";
  };

  smithaySrc = builtins.fetchGit {
    url = "https://github.com/Smithay/smithay.git";
    rev = "ff5fa7df392cecfba049ffed55cdaa4e98a8e7ef";
  };

  # ------------------------------------------------------------
  # Wayland Protocols 1.50
  # ------------------------------------------------------------

  wayland-protocols-1_50 = wayland-protocols.overrideAttrs (oldAttrs: {
    version = "1.50";

    src = fetchurl {
      url = "https://gitlab.freedesktop.org/wayland/wayland-protocols/-/releases/1.50/downloads/wayland-protocols-1.50.tar.xz";
      hash = "sha256-RGDCDPz2i5lKXuIG7RX8Ga0xLxbJYHUYboOw4/SqSKU=";
    };
  });

  # ------------------------------------------------------------
  # Mesa for Android Container
  # ------------------------------------------------------------

  mesa-for-android-container =
    (mesa.override {
      wayland-protocols = wayland-protocols-1_50;

      galliumDrivers = [
        "freedreno"
        "zink"
        "llvmpipe"
      ];

      vulkanDrivers = [
        "freedreno"
      ];

      eglPlatforms = [
        "x11"
        "wayland"
      ];

      vulkanLayers = [ ];
    }).overrideAttrs
      (oldAttrs: {
        pname = "mesa-for-android-container";
        version = "27.0.0-devel-20261129-r1";

        src = fetchFromGitHub {
          owner = "lfdevs";
          repo = "mesa-for-android-container";
          rev = "mesa-27.0.0-devel-20261129-r1";
          hash = "sha256-zwdd6upGM2+RoZlOBNO8dyHU0A67q/mDEF0OwQUFeuU=";
        };

        mesonFlags =
          (lib.filter (
            flag:
            !(lib.hasPrefix "-Dfreedreno-kmds=" flag)
            && !(lib.hasPrefix "-Dgbm=" flag)
            && !(lib.hasPrefix "-Dlibgbm-external=" flag)
            && !(lib.hasPrefix "-Dgallium-va=" flag)
            && !(lib.hasPrefix "-Dgallium-mediafoundation=" flag)
            && !(lib.hasPrefix "-Dtools=" flag)
            && !(lib.hasPrefix "-Damdgpu-virtio=" flag)
          ) oldAttrs.mesonFlags)
          ++ [
            "-Dfreedreno-kmds=kgsl"
            "-Dgbm=enabled"
            "-Dlibgbm-external=false"
            "-Dgallium-va=disabled"
            "-Dgallium-mediafoundation=disabled"
            "-Dtools="
          ];

        postInstall = (oldAttrs.postInstall or "") + ''
          mkdir -p "$spirv2dxil"
          touch "$spirv2dxil/.empty-output"
        '';

        meta = oldAttrs.meta // {
          description = "Mesa with Android KGSL, Freedreno, Zink and Turnip support";
          homepage = "https://github.com/lfdevs/mesa-for-android-container";
          platforms = [ "aarch64-linux" ];
        };
      });

  # ------------------------------------------------------------
  # Patched Niri / Smithay / Anland sources
  # ------------------------------------------------------------

  patchedSources = stdenvNoCC.mkDerivation {
    pname = "niri-anland-sources";
    version = "26.04";

    dontUnpack = true;

    nativeBuildInputs = [
      patch
    ];

    installPhase = ''
      runHook preInstall

      mkdir -p "$out/niri" \
        "$out/smithay-latest" \
        "$out/anland-overlay/producers/niri/anland_backend"

      cp -a ${niriSrc}/. "$out/niri/"
      cp -a ${smithaySrc}/. "$out/smithay-latest/"

      test -f "$out/smithay-latest/Cargo.toml"

      chmod -R u+w \
        "$out/niri" \
        "$out/smithay-latest"

      # Apply Anland patches.
      patch --batch --forward --fuzz=0 -Np1 \
        -d "$out/niri" \
        -i ${anlandSrc}/producers/niri/Arch_v5/niri.patch

      patch --batch --forward --fuzz=0 -Np1 \
        -d "$out/smithay-latest" \
        -i ${anlandSrc}/producers/niri/Arch_v5/smithay.patch

      # Copy Anland backend overlay.
      test -f ${anlandSrc}/producers/niri/Arch_v5/niri/mod.rs

      cp -aL \
        ${anlandSrc}/producers/niri/Arch_v5/niri/. \
        "$out/anland-overlay/producers/niri/anland_backend/"

      mkdir -p "$out/niri/src/backend/anland"

      cp -a \
        "$out/anland-overlay/producers/niri/anland_backend/." \
        "$out/niri/src/backend/anland/"

      test -f "$out/niri/src/backend/anland/mod.rs"

      # Copy Anland CMake bridge sources.
      cp -a \
        ${anlandSrc}/CMakeLists.txt \
        ${anlandSrc}/common \
        ${anlandSrc}/daemon \
        ${anlandSrc}/libdisplay_daemon \
        ${anlandSrc}/libdisplay_consumer \
        ${anlandSrc}/libdisplay_producer \
        "$out/anland-overlay/"

      runHook postInstall
    '';
  };

  # ------------------------------------------------------------
  # libdisplay-info compatibility
  # ------------------------------------------------------------

  libdisplay-info-compat = libdisplay-info.overrideAttrs (oldAttrs: {
    version = "0.3.0";

    src = fetchFromGitLab {
      domain = "gitlab.freedesktop.org";
      owner = "emersion";
      repo = "libdisplay-info";
      rev = "0.3.0";
      hash = "sha256-nXf2KGovNKvcchlHlzKBkAOeySMJXgxMpbi5z9gLrdc=";
    };
  });

  # ------------------------------------------------------------
  # Niri-Anland
  # ------------------------------------------------------------

  niri-anland = rustPlatform.buildRustPackage {
    pname = "niri-anland";
    version = "26.04";

    src = patchedSources;

    cargoRoot = "niri";
    buildAndTestSubdir = "niri";

    cargoLock = {
      lockFile = "${patchedSources}/niri/Cargo.lock";
    };

    # Build-time tools
    nativeBuildInputs = [
      cmake
      pkg-config
      makeWrapper
      rustPlatform.bindgenHook
      llvmPackages.libclang
    ];

    # Libraries linked by Niri / Smithay / Anland
    buildInputs = [
      libdrm
      libinput
      seatd
      libdisplay-info-compat
      libxkbcommon
      mesa-for-android-container
      libglvnd
      wayland
      pango
      cairo
      pixman
      pipewire
      systemd
    ];

    LIBCLANG_PATH = "${llvmPackages.libclang.lib}/lib";

    # Build Anland CMake bridge
    preBuild = ''
      export ANLAND_NIRI_BRIDGE_BUILD="$TMPDIR/anland-bridge"

      cmake \
        -S "${patchedSources}/anland-overlay/producers/niri/anland_backend" \
        -B "$ANLAND_NIRI_BRIDGE_BUILD" \
        -DCMAKE_BUILD_TYPE=Release

      cmake --build "$ANLAND_NIRI_BRIDGE_BUILD" \
        --parallel "$NIX_BUILD_CORES"
    '';

    cargoBuildFlags = [
      "--bin"
      "niri"
    ];

    cargoInstallFlags = [
      "--bin"
      "niri"
    ];

    doCheck = false;

    # Install Anland bridge and Niri
    postInstall = ''
      mkdir -p "$out/lib"

      install -Dm755 \
        "$TMPDIR/anland-bridge/libanland_niri_bridge.so" \
        "$out/lib/libanland_niri_bridge.so"

      install -Dm755 \
        "$TMPDIR/anland-bridge/common/libdisplay_producer/libdisplay_producer.so" \
        "$out/lib/libdisplay_producer.so"

      mv "$out/bin/niri" "$out/bin/niri-anland"

      wrapProgram "$out/bin/niri-anland" \
        --prefix PATH : "${
          lib.makeBinPath [
            xwayland
            xwayland-satellite
          ]
        }" \
        --prefix LD_LIBRARY_PATH : "$out/lib:${mesa-for-android-container}/lib:${wayland}/lib:${libglvnd}/lib" \
        --set ANLAND 1 \
        --set ANLAND_PRESENT_BACKEND legacy \
        --set-default ANLAND_SOCKET /run/display.sock \
        --run 'export XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/tmp/xdg-runtime-$(id -u)}"' \
        --set __EGL_VENDOR_LIBRARY_FILENAMES "${mesa-for-android-container}/share/glvnd/egl_vendor.d/50_mesa.json" \
        --set LIBGL_DRIVERS_PATH "${mesa-for-android-container}/lib/dri" \
        --set-default MESA_LOADER_DRIVER_OVERRIDE kgsl \
        --set-default GALLIUM_DRIVER kgsl \
        --set-default FD_FORCE_KGSL 1 \
        --set-default MESA_VK_DEVICE_SELECT_FORCE_DEFAULT_DEVICE 1 \
        --set-default FD_DEV_FEATURES enable_tp_ubwc_flag_hint=1 \
        --set-default ANLAND_SKIP_IMPLICIT_SYNC_WAIT 1 \
        --set-default ANLAND_DRM_DEVICE /dev/dri/renderD128 \
        --run 'export XWAYLAND_GBM_DEVICE="''${XWAYLAND_GBM_DEVICE:-$ANLAND_DRM_DEVICE}"' \
        --set-default QT_QPA_PLATFORM wayland \
        --unset DISPLAY

      install -Dm644 \
        "${patchedSources}/niri/resources/default-config.kdl" \
        "$out/share/doc/niri-anland/default-config.kdl"

      install -Dm644 \
        "${patchedSources}/niri/LICENSE" \
        "$out/share/licenses/niri-anland/LICENSE"
    '';

    meta = {
      description = "Niri Wayland compositor with the Anland display backend";
      homepage = "https://github.com/SuperTurtleDev/anland";
      license = lib.licenses.gpl3Plus;
      platforms = [ "aarch64-linux" ];
      mainProgram = "niri-anland";
    };
  };

in
{
  environment.packages = [
    niri-anland
  ];
}
