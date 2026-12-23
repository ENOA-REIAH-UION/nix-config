{ pkgs, config, ... }:

{
  home.packages = with pkgs; [
    niri
  ];

  xdg.configFile."niri/config.kdl".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/home/nix-on-droid/gui/niri/conf/config.kdl";
}
