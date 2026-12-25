{
  pkgs,
  config,
  neomacs,
  emacsclientPtyWorkaround ? false,
  ...
}:

let
  package = neomacs.packages.${pkgs.stdenv.hostPlatform.system}.default;
  configDir = "${config.home.homeDirectory}/nix-config/home/base/core/editors/neomacs/emacs";

  # Android chroot environments may lack a usable controlling TTY.
  # See https://github.com/canonical/lxd/issues/1724 for background on
  # terminal handling in container environments.
  # Use util-linux `script` to allocate a PTY for emacsclient.
  emacsclient = pkgs.writeShellScriptBin "emacsclient" ''
    exec ${pkgs.util-linux}/bin/script -qef /dev/null -- \
      ${package}/bin/emacsclient "$@"
  '';
in
{
  home.packages = [
    package
  ]
  ++ pkgs.lib.optionals emacsclientPtyWorkaround [
    (pkgs.lib.hiPrio emacsclient)
  ];

  xdg.configFile."emacs".source = config.lib.file.mkOutOfStoreSymlink configDir;

  services.emacs = {
    enable = true;
    package = package;
  };
}
