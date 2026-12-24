{ config, pkgs, ... }:

let
  fonts = with pkgs; [
    nerd-fonts.fira-code
    lxgw-wenkai
  ];
in
{
  # Do not use `terminal.font` because running Nix-on-Droid in a chroot
  # introduces SELinux issues that prevent SAF from accessing the font file.
  build.activation.copyTerminalFont = ''
    install -Dm644 \
      "${pkgs.nerd-fonts.fira-code}/share/fonts/truetype/NerdFonts/FiraCode/FiraCodeNerdFontMono-Regular.ttf" \
      "${config.user.home}/.termux/font.ttf"
  '';

  environment.packages = [ pkgs.fontconfig ] ++ fonts;

  environment.etc."fonts/fonts.conf".source = pkgs.makeFontsConf {
    fontDirectories = fonts;
  };

  environment.etc."fonts/conf.d/52-default-fonts.conf".text = ''
    <?xml version="1.0"?>
    <!DOCTYPE fontconfig SYSTEM "fonts.dtd">
    <fontconfig>
      <alias binding="same">
        <family>sans-serif</family>
        <prefer>
          <family>FiraCode Nerd Font Mono</family>
          <family>LXGW WenKai Screen</family>
        </prefer>
      </alias>
      <alias binding="same">
        <family>serif</family>
        <prefer>
          <family>FiraCode Nerd Font Mono</family>
          <family>LXGW WenKai Screen</family>
        </prefer>
      </alias>
      <alias binding="same">
        <family>monospace</family>
        <prefer>
          <family>FiraCode Nerd Font Mono</family>
          <family>LXGW WenKai Screen</family>
        </prefer>
      </alias>
    </fontconfig>
  '';
}
