{
  pkgs,
  config,
  lib,
  neomacs,
  ...
}:

let
  cfg = config.programs.emacsclient.ptyWorkaround.enable;

  package =
    (pkgs.emacsPackagesFor neomacs.packages.${pkgs.stdenv.hostPlatform.system}.default)
    .emacsWithPackages
      (epkgs: [
        epkgs.vterm
      ]);

  configDir = "${config.home.homeDirectory}/nix-config/home/base/core/editors/neomacs/emacs";

  # Android chroot environments may lack a usable controlling TTY.
  # See https://github.com/canonical/lxd/issues/1724 for background on
  # terminal handling in container environments.
  # Use util-linux `script` to allocate a PTY for emacsclient.
  #
  # In Chroot environments, ensure the Emacs daemon belongs to the
  # Nix-on-Droid application's cgroup v2 before starting the session.
  # If cgroup v2 membership has not been configured, start the daemon
  # explicitly with `emacs --fg-daemon` before invoking emacsclient.
  # Otherwise, allowing emacsclient to start the daemon automatically
  # may leave a background process outside the application's lifecycle,
  # causing it to persist after the terminal session or application exits.
  emacsclient = pkgs.writeShellScriptBin "emacsclient" ''
    printf -v cmd '%q ' ${package}/bin/emacsclient "$@"
    SHELL=${pkgs.runtimeShell} exec \
      ${pkgs.util-linux}/bin/script -qefc "$cmd" /dev/null
  '';

in
{
  options.programs.emacsclient.ptyWorkaround.enable =
    lib.mkEnableOption "PTY workaround for emacsclient";

  config = {
    home.packages = [
      package
    ]
    ++ lib.optionals cfg [
      (lib.hiPrio emacsclient)
    ];

    xdg.configFile."emacs".source = config.lib.file.mkOutOfStoreSymlink configDir;

    # NOTE: `services.emacs` relies on systemd (`systemctl`) to manage the daemon.
    # It is unavailable in Android PRoot and chroot environments without systemd.
    services.emacs = {
      enable = true;
      package = package;
    };
  };
}
