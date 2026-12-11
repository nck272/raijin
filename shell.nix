{ pkgs ? import <nixpkgs> { } }:

pkgs.mkShell {
  name = "raijin";

  nativeBuildInputs = with pkgs; [
    zig_0_17
    fzf
  ];

  shellHook = ''
    raijin() {
      local dir

      dir="$(
        fzf \
          --layout=reverse \
          --walker=dir,hidden,follow
      )" || return

      [ -n "$dir" ] || return 0
      cd -- "$dir"
    }
  '';
}
