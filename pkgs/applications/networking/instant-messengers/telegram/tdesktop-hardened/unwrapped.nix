{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchpatch2,
  callPackage,
  pkg-config,
  cmake,
  ninja,
  python3,
  qtshadertools,
  tdlib,
  tg_owt ? callPackage ./tg_owt.nix { inherit stdenv; },
  qtbase,
  qtsvg,
  qtwayland,
  kcoreaddons,
  lz4,
  xxhash,
  ffmpeg,
  protobuf,
  openal-soft,
  minizip-ng-compat,
  range-v3,
  tl-expected,
  hunspell,
  gobject-introspection,
  rnnoise,
  microsoft-gsl,
  boost,
  ada,
  pango,
  libpulseaudio,
  tlottie,
  libfido2,
  libavif,
  libheif,
  libjxl,
  libicns,
  wallet-engine,
  apple-sdk_15,
  swift,
  darwin,
  nix-update-script,
}:

# Main reference:
# - This package was originally based on the Arch package but all patches are now upstreamed:
#   https://git.archlinux.org/svntogit/community.git/tree/trunk/PKGBUILD?h=packages/tdesktop-hardened
# Other references that could be useful:
# - https://git.alpinelinux.org/aports/tree/testing/tdesktop-hardened/APKBUILD
# - https://github.com/void-linux/void-packages/blob/master/srcpkgs/tdesktop-hardened/template

let
  # the fork pins a newer desktop-app/patches revision than the shared
  # wallet-engine package (used by telegram-desktop) does
  wallet-engine' = wallet-engine.overrideAttrs {
    patches = [
      (fetchpatch2 {
        url = "https://github.com/desktop-app/patches/raw/cb0462cbe5e54f7db94d91a5986ecd32ce65943b/wallet-engine.patch";
        hash = "sha256-1fou+1q4sBqdYSFGH+A8XXi6H0oZfJb7k9F4bR47iJw=";
      })
    ];
  };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "tdesktop-hardened-unwrapped";
  version = "0.0.26";

  src = fetchFromGitHub {
    owner = "fmeef";
    repo = "tdesktop-hardened";
    rev = "v${finalAttrs.version}";
    fetchSubmodules = true;
    hash = "sha256-HFe4wT5EEPB3knk+urJ+ZUQQMJI5CbGxbDberin9v2c=";
  };

  postPatch = ''
    # link the prebuilt twidget-helper instead of running cargo during the build
    cp ${./lib_widget_helper_rust.cmake} Telegram/cmake/lib_widget_helper_rust.cmake

    substituteInPlace Telegram/cmake/telegram_apple_swift_runtime.cmake \
     --replace-warn 'COMMAND "''${swift_bin_dir}/swift-stdlib-tool"' 'COMMAND true' \
     --replace-warn 'COMMAND xcrun swift-stdlib-tool'                'COMMAND true'
  ''
  + lib.optionalString stdenv.hostPlatform.isDarwin ''
    # `codesign --display` is unavailable in the sandbox, read the helper's
    # signature (cdhash, flags, entitlements) from the Mach-O file instead
    substituteInPlace Telegram/cmake/widget_helper_identity.py \
      --replace-fail 'def main():' "$(cat ${./widget_helper_identity_macho.py})"$'\n\ndef main():'
  '';

  nativeBuildInputs = [
    pkg-config
    cmake
    ninja
    python3
    qtshadertools
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    gobject-introspection
  ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [
    swift
    # TelegramWidgetHelper is signed with entitlements right after linking
    darwin.sigtool
  ];

  buildInputs = [
    qtbase
    qtsvg
    lz4
    xxhash
    ffmpeg
    openal-soft
    minizip-ng-compat
    range-v3
    tl-expected
    rnnoise
    tg_owt
    microsoft-gsl
    boost
    ada
    libfido2
    (tdlib.override { tde2eOnly = true; })
    tlottie
    wallet-engine'
    finalAttrs.passthru.twidget-helper
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    protobuf
    qtwayland
    kcoreaddons
    hunspell
    pango
    # headers for lib_webrtc's loopback ADM, libpulse itself is dlopen'ed
    libpulseaudio
  ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [
    apple-sdk_15
    libicns
    libavif
    libheif
    libjxl
  ];

  dontWrapQtApps = true;

  # TelegramWidgetHelper is stripped and signed during the build and Telegram pins
  # its cdhash; stripping it again would replace the signature
  stripExclude = [ "TelegramWidgetHelper" ];

  cmakeFlags = [
    # We're allowed to used the API ID of the Snap package:
    (lib.cmakeFeature "TDESKTOP_API_ID" "611335")
    (lib.cmakeFeature "TDESKTOP_API_HASH" "d524b414d21f4d37f08684c1df41ac9c")
  ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [
    (lib.cmakeFeature "CMAKE_Swift_COMPILER_TARGET" stdenv.hostPlatform.swift.triple)
  ];

  installPhase = lib.optionalString stdenv.hostPlatform.isDarwin ''
    runHook preInstall

    mkdir -p $out/Applications
    cp -r "${finalAttrs.meta.mainProgram}.app" $out/Applications
    ln -sr "$out/Applications/${finalAttrs.meta.mainProgram}.app/Contents/MacOS" $out/bin

    runHook postInstall
  '';

  passthru = {
    inherit tg_owt;
    wallet-engine = wallet-engine';
    twidget-helper = callPackage ./twidget-helper.nix {
      inherit (finalAttrs) src version;
    };
    updateScript = nix-update-script { };
  };

  meta = {
    description = "Telegram Desktop messaging app";
    longDescription = ''
      Desktop client for the Telegram messenger, based on the Telegram API and
      the MTProto secure protocol.
    '';
    license = lib.licenses.gpl3Only;
    platforms = lib.platforms.all;
    homepage = "https://desktop.telegram.org/";
    changelog = "https://github.com/telegramdesktop/tdesktop/releases/tag/v${finalAttrs.version}";
    maintainers = with lib.maintainers; [ nickcao ];
    # the fork names the executable "Telegram" on Linux only
    mainProgram = if stdenv.hostPlatform.isLinux then "Telegram" else "TDesktop Hardened";
  };
})
