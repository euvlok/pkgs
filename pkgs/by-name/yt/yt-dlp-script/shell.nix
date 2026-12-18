let
  pkgs = import ../../../.. { };
in
pkgs.mkShellNoCC {
  packages = [ pkgs.bashNonInteractive ] ++ pkgs.yt-dlp-script.buildInputs;
}
