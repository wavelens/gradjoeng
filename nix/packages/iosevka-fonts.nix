/*
 * SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
 *
 * SPDX-License-Identifier: MIT
 */

# The two faces of Iosevka the console draws with, taken from the upstream release's TTF package
# (SIL Open Font License 1.1; the release zip carries no license file, so the one at the release's
# tag is installed beside the fonts), and a narrow set of each, made here from those two by
# narrow-font.py: the same outlines and advances at `narrowWidth` of their width (the release
# has no cut narrower than its regular one; the license allows a modified face under the same
# license, and names no reserved font name). Gradjöng reads all four from GRADJOENG_FONT_DIR.
{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
  python3,
  narrowWidth ? "0.85",
}:

let
  version = "34.9.0";
  faces = [ "Iosevka-Regular.ttf" "Iosevka-Bold.ttf" ];
in
stdenvNoCC.mkDerivation {
  pname = "iosevka-fonts";
  inherit version;

  src = fetchurl {
    url = "https://github.com/be5invis/Iosevka/releases/download/v${version}/PkgTTF-Iosevka-${version}.zip";
    hash = "sha256-xhoQuIC/MIf5giF0I/oodqk4A70qGQH7xSq4DHMp9xY=";
  };

  license = fetchurl {
    url = "https://raw.githubusercontent.com/be5invis/Iosevka/v${version}/LICENSE.md";
    hash = "sha256-S6U8fByzknmq5fjX0iBUxIXHEWmSDlo27QmLEV4uPF0=";
  };

  nativeBuildInputs = [ unzip (python3.withPackages (p: [ p.fonttools ])) ];

  dontUnpack = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/fonts/truetype $out/share/doc/iosevka
    unzip -j -q $src ${lib.concatStringsSep " " faces} -d $out/share/fonts/truetype
    for face in Regular Bold; do
      python3 ${./narrow-font.py} $out/share/fonts/truetype/Iosevka-$face.ttf $out/share/fonts/truetype/Iosevka-Narrow-$face.ttf ${narrowWidth}
    done
    install -Dm644 $license $out/share/doc/iosevka/LICENSE.md
    runHook postInstall
  '';

  meta = {
    description = "Iosevka's regular and bold faces, from the upstream release, and a narrow set of each";
    homepage = "https://github.com/be5invis/Iosevka";
    license = lib.licenses.ofl;
    platforms = lib.platforms.all;
  };
}
