/*
 * SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
 *
 * SPDX-License-Identifier: MIT
 */

{
  lib,
  stdenvNoCC,
  godot,
  makeWrapper,
  makeDesktopItem,
  copyDesktopItems,
  dejavu_fonts,
  inter,
  makeFontsConf,
  callPackage,
  iosevkaFonts ? callPackage ./iosevka-fonts.nix { },
  # A directory of the operator's own font files for `--font` (a path as a string: it is
  # named to the binary, not copied into the store, and nothing of it is in this repository).
  extraFontDir ? null,
  # A directory of the operator's own audio files for `--music-dir` (a path as a string: it is
  # named to the binary, not copied into the store, and nothing of it is in this repository).
  musicDir ? null,
  release ? false,
}:

let
  inherit (stdenvNoCC.hostPlatform) isDarwin;
  preset = if isDarwin then "macOS" else "Linux";
  fontsConf = makeFontsConf { fontDirectories = [
    dejavu_fonts
    inter
  ]; };
  fontDir = "${iosevkaFonts}/share/fonts/truetype";
  wrapperArgs = lib.concatStringsSep " " (
    [ "--add-flags" (if release then ''"--"'' else ''"--main-pack $out/share/gradjoeng/gradjoeng.pck --"'') ]
    ++ [ "--set-default" "GRADJOENG_FONT_DIR" fontDir ]
    ++ lib.optionals (extraFontDir != null) [ "--set-default" "GRADJOENG_EXTRA_FONT_DIR" (toString extraFontDir) ]
    ++ lib.optionals (musicDir != null) [ "--set-default" "GRADJOENG_MUSIC_DIR" (toString musicDir) ]
    ++ lib.optionals (!isDarwin) [ "--set-default" "FONTCONFIG_FILE" "${fontsConf}" ]
  );
in
stdenvNoCC.mkDerivation {
  pname = if release then "gradjoeng-release" else "gradjoeng";
  version = "0.9.0";

  src = lib.fileset.toSource {
    root = ../..;
    fileset = lib.fileset.unions [
      ../../project.godot
      ../../export_presets.cfg
      ../../main.tscn
      ../../icon.svg
      ../../icons
      ../../src
      ../../tests
      ../../events/1.log
    ];
  };

  nativeBuildInputs = [
    godot
    makeWrapper
  ] ++ lib.optionals (!isDarwin) [
    copyDesktopItems
  ];

  desktopItems = lib.optionals (!isDarwin) [
    (makeDesktopItem {
      name = "gradjoeng";
      desktopName = "Gradjöng";
      comment = "Live view of Gradient CI events";
      exec = "gradjoeng";
      icon = "gradjoeng";
      categories = [ "Development" ];
      keywords = [ "gradient" "ci" "nix" "builds" ];
      terminal = false;
      # the id Godot gives its windows on Wayland, the same for every project: the desktop
      # ties the window to this entry (its name, its icon) by it
      startupWMClass = "org.godotengine.Godot";
    })
  ];

  buildPhase = let
    templates = if isDarwin then
      "$HOME/Library/Application Support/Godot/export_templates/"
    else
      "$HOME/.local/share/godot/export_templates";
  in ''
    runHook preBuild

    export HOME=$TMPDIR
    godot --headless --path . --import
    mkdir -p build
  '' + (if release then ''
    mkdir -p "${templates}"
    ln -s ${godot.export-template}/share/godot/export_templates/* "${templates}"
    godot --headless --path . --export-release ${preset} ${if isDarwin then "build/gradjoeng.app" else "build/gradjoeng"}
  '' else ''
    godot --headless --path . --export-pack ${preset} build/gradjoeng.pck
  '') + ''

    runHook postBuild
  '';

  doCheck = true;
  checkPhase = ''
    runHook preCheck
    export GRADJOENG_FONT_DIR=${fontDir}
    patchShebangs tests/run.sh
    tests/run.sh
    runHook postCheck
  '';

  installPhase =
    ''
      runHook preInstall
      install -Dm644 icons/gradjoeng.svg $out/share/icons/hicolor/scalable/apps/gradjoeng.svg
      for size in 16 32 48 64 128 256 512 1024; do
        install -Dm644 icons/hicolor/"$size"x"$size"/apps/gradjoeng.png \
          $out/share/icons/hicolor/"$size"x"$size"/apps/gradjoeng.png
      done
    ''
    + (
      if release then
        if isDarwin then ''
          mkdir -p $out/Applications
          cp -R build/gradjoeng.app $out/Applications/
          mkdir -p $out/bin
          makeWrapper $out/Applications/gradjoeng.app/Contents/MacOS/gradjoeng $out/bin/gradjoeng ${wrapperArgs}
        ''
      else ''
          install -Dm755 build/gradjoeng $out/share/gradjoeng/gradjoeng
          mkdir -p $out/nix-support
          echo "file binary-dist $out/share/gradjoeng/gradjoeng" >> $out/nix-support/hydra-build-products
          makeWrapper $out/share/gradjoeng/gradjoeng $out/bin/gradjoeng ${wrapperArgs}
        ''
    else ''
      install -Dm644 build/gradjoeng.pck $out/share/gradjoeng/gradjoeng.pck
      makeWrapper ${lib.getExe godot} $out/bin/gradjoeng ${wrapperArgs}
    ''
    )
    + ''
      runHook postInstall
    '';

  meta = {
    description = "Live view of Gradient CI events";
    mainProgram = "gradjoeng";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
}
