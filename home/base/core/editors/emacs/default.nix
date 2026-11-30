{
  pkgs,
  config,
  neomacs,
  ...
}:

{
  home.packages = [
    neomacs.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  xdg.configFile."emacs".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/home/base/core/editors/neomacs/emacs";
}
