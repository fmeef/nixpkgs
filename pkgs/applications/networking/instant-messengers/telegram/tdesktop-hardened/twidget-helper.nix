{
  lib,
  rustPlatform,
  src,
  version,
}:

# The widget helper's Rust serving (twidget's helper_ffi, with Nova from nova-safe and
# widget-sandbox's engine inside). Its workspace reaches into the sibling submodules
# through relative paths, so it is built from tdesktop's own checkout to keep the three
# submodules at the revisions tdesktop pins.
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "twidget-helper";
  inherit src version;

  __structuredAttrs = true;

  sourceRoot = "${finalAttrs.src.name}/Telegram/ThirdParty";
  cargoRoot = "twidget/rust";
  buildAndTestSubdir = "twidget/rust/crates/helper_ffi";

  cargoHash = "sha256-NAjFvRuwebJ3sWVNhnEfyzBa3i8MTFG3lHJ7f3Keqb4=";

  # Matches Telegram/cmake/build_widget_helper_rust.cmake
  env.CARGO_PROFILE_RELEASE_OVERFLOW_CHECKS = "true";

  postInstall = ''
    install -Dm644 twidget/rust/crates/helper_ffi/include/twidget_helper.h -t "$out/include"
    # only the static library is linked by TelegramWidgetHelper
    rm -f "$out"/lib/*.rlib
  '';

  meta = {
    description = "Rust widget helper library for Telegram Desktop";
    homepage = "https://github.com/TelegramMessenger/twidget";
    # twidget is BSD-3-Clause, nova-safe is MPL-2.0; widget-sandbox declares no license
    license = with lib.licenses; [
      bsd3
      mpl20
    ];
    maintainers = with lib.maintainers; [ nickcao ];
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
})
