{
  config,
  lib,
  pkgs,
  ...
}:

# ==================
# Based on:
# https://github.com/Yeshey/nixOS-Config/blob/f6de7159789cb00b6661997d77b9e93a589f8787/modules/hosts/nix-on-droid%20%5BN%5D/root-droid.nix
#
# 仅适用于 KernelSU（已在 KernelSU 4.2.0 上测试）。
# 其他 root 方案（如 Magisk 等）未经验证，行为可能不同。
#
# 在原有 PRoot 登录方式之外，增加通过 /system/bin/chroot
# 直接进入 Nix 环境的方式，并支持 root 和普通用户两种身份。
#
# 注意：Chroot 不会隔离 SELinux 安全上下文。普通用户模式虽然会通过
# setpriv 切换 UID/GID，但进程仍使用 KernelSU su 提供的 SELinux 上下文，
# 与 PRoot 下直接以应用身份运行的进程不同。
#
# 因此，在 Chroot 中执行 nix-on-droid switch 后，即使相关文件实际存在，
# 切回 PRoot 也可能因 SELinux 策略限制而无法访问。例如：
# proot error: '/data/data/com.termux.nix/files/usr/bin/sh' not found
# 这并不一定意味着文件丢失，而可能是 PRoot 无法访问其 SELinux 标签。
# 可根据实际情况使用 restorecon 恢复默认上下文，或使用 chcon 修正。
#
# 另外，文件所有权取决于创建文件时使用的 UID/GID：
# root 模式或通过 sudo 创建的文件通常归 root 所有；
# 普通用户模式下直接创建的文件则仍归应用用户所有。
# root 所有的文件也可能导致 PRoot 无法正常访问或修改。
#
# 如有需要，可在 root 环境下执行 sweep-store，
# 将 Nix Store 中顶层归 root 所有的文件递归调整为应用 UID/GID。
# 注意，这只能修复文件的所有者，即便如此仍可能因 SELinux 限制而无法访问。
# ==================

let
  # ============================================================
  # Paths
  # ============================================================

  appData = "/data/data/com.termux.nix";
  appPackage = "com.termux.nix";

  filesUsr = "${appData}/files/usr";
  chrootPath = "${appData}/files/chroot";

  installationDir = config.build.installationDir;
  userHome = config.user.home;
  userName = config.user.userName;

  setpriv = "${pkgs.util-linux}/bin/setpriv";

  loginChrootPath = "${filesUsr}/bin/login-chroot";

  # ============================================================
  # Fake sudo
  # ============================================================

  fake-sudo-pkg = pkgs.writeScriptBin "sudo" ''
    #!/system/bin/sh
    exec /system/bin/su -c "$*"
  '';

  # ============================================================
  # Sweep Nix store ownership
  # ============================================================

  sweep-store-pkg = pkgs.writeScriptBin "sweep-store" ''
    #!/system/bin/sh
    set -eu

    NOD_UID=$(/system/bin/stat -c %u ${appData})
    NOD_GID=$(/system/bin/stat -c %g ${appData})

    echo "Sweeping Nix store ownership..."
    echo "Target UID:GID: $NOD_UID:$NOD_GID"

    /system/bin/find ${filesUsr}/nix/store \
      -maxdepth 1 \
      -user root \
      -exec /system/bin/chown -R "$NOD_UID:$NOD_GID" {} \;

    echo "Done."
  '';

  # ============================================================
  # login-chroot
  # ============================================================

  login-chroot = pkgs.writeScript "login-chroot" ''
    #!/system/bin/sh
    set -eu

    APP_DATA=${appData}
    APP_PACKAGE=${appPackage}
    FILES_USR=${filesUsr}
    CHROOT_PATH=${chrootPath}

    SET_PRIV=${setpriv}

    # ==========================================================
    # Android application cgroup v2
    # ==========================================================

    # 将启动进程迁移到 Nix-on-Droid 应用对应的 cgroup，
    # 确保后续 Chroot 及其子进程都能继承应用的 cgroup 归属。
    #
    # 例如，emacs --daemon 会主动脱离 Shell 和终端会话，
    # 这是 Emacs 预期设计：守护进程不应该跟着启动它的 Shell 一起退出。
    # 所以 Emacs 会主动变成孤儿进程，由 PID 1 收养，而不是继续以 Shell 作为 PPID。
    #
    # 这本身没什么问题。即使关闭当前终端会话，Emacs daemon 也会继续在后台运行，
    # 其他会话仍然可以正常连接。
    #
    # 而且，在正常的 Termux 环境中，即使 daemon 还在后台运行，
    # 结束终端应用后，Android 也会自动清理这个应用所属的进程，也不会在后台继续残留。
    # 参考：https://github.com/termux/termux-packages/issues/4206
    #
    # 但在 su / Chroot 环境中，情况就不太一样了。
    # 这些脱离了应用 cgroup 的孤儿进程，可能在终端甚至整个应用退出后，
    # 依然长期残留在后台，根本不会跟着应用一起被清理。
    #
    # 之前 Nushell 在后台疯狂空转、直接吃满 CPU 的 Bug 就是类似的情况。
    # 可以往下翻找搜索了解一下，最后的解决方法是利用信号机制，
    # 让进程在成为孤儿进程之前就主动结束自己，避免 su 下孤儿进程残留后台。
    #
    # 可问题是，emacs --daemon 本来就预期成为孤儿进程，
    # 而不是跟着 Shell 的生命周期。
    #
    # 所以干脆换个思路：直接把启动进程迁移到应用对应的 cgroup，
    # 这样即使后续进程主动脱离 Shell、变成孤儿进程，
    # 也依然属于 Nix-on-Droid 应用，继续受到 Android 应用生命周期的管理。
    #
    # 不过有一说一，Emacs 还好，至少它在后台是真不吃 CPU。
    # 之前那个 Nushell 的后台残留是真的逆天，直接无限空转，
    # 把我的所有 CPU 核心都吃满了😡😡😡

    move_to_app_cgroup() {
      _uid=$(/system/bin/stat -c '%u' "$APP_DATA") || {
        printf '%s\n' "ERROR: Cannot determine application UID." >&2
        return 1
      }

      _app_pid=
      _app_cgroup=

      # Locate the Android application process.
      _app_pids=$(
        /system/bin/pgrep -f '^com[.]termux[.]nix$' 2>/dev/null
      ) || _app_pids=

      for _pid in $_app_pids; do
        [ -r "/proc/$_pid/cgroup" ] || continue

        _candidate_cgroup=

        while IFS=: read -r _hierarchy _controllers _path; do
          if [ "$_hierarchy" = 0 ]; then
            _candidate_cgroup=$_path
            break
          fi
        done < "/proc/$_pid/cgroup" || continue

        # Require the exact application UID and PID cgroup.
        if [ "$_candidate_cgroup" = "/apps/uid_$_uid/pid_$_pid" ]; then
          _app_pid=$_pid
          _app_cgroup=$_candidate_cgroup
          break
        fi
      done

      if [ -z "$_app_pid" ]; then
        printf '%s\n' "ERROR: Cannot find the Android application cgroup." >&2
        return 1
      fi

      _target="/sys/fs/cgroup$_app_cgroup"

      if [ ! -d "$_target" ] || [ ! -f "$_target/cgroup.procs" ]; then
        printf 'ERROR: Application cgroup does not exist: %s\n' "$_target" >&2
        return 1
      fi

      # Move the launcher process into the application cgroup.
      if ! printf '%s\n' "$$" > "$_target/cgroup.procs"; then
        printf 'ERROR: Failed to migrate PID %s into %s\n' "$$" "$_target" >&2
        return 1
      fi

      # Verify migration using shell built-ins.
      _actual_cgroup=

      while IFS=: read -r _hierarchy _controllers _path; do
        if [ "$_hierarchy" = 0 ]; then
          _actual_cgroup=$_path
          break
        fi
      done < "/proc/$$/cgroup" || {
        printf '%s\n' "ERROR: Cannot verify launcher cgroup." >&2
        return 1
      }

      if [ "$_actual_cgroup" != "$_app_cgroup" ]; then
        printf '%s\n' "ERROR: cgroup migration verification failed." >&2
        printf 'Expected: %s\n' "$_app_cgroup" >&2
        printf 'Actual:   %s\n' "$_actual_cgroup" >&2
        return 1
      fi
    }

    # ==========================================================
    # XDG runtime directory (inside Chroot)
    # ==========================================================

    setup_runtime_dir() {
      _uid="$1"
      _gid="$2"
      _runtime_dir="/tmp/xdg-runtime-$_uid"

      # Reject symlinks and non-directory objects.
      if [ -L "$_runtime_dir" ]; then
        printf 'ERROR: XDG_RUNTIME_DIR must not be a symlink: %s\n' "$_runtime_dir" >&2
        return 1
      fi

      if [ -e "$_runtime_dir" ] && [ ! -d "$_runtime_dir" ]; then
        printf 'ERROR: XDG_RUNTIME_DIR is not a directory: %s\n' "$_runtime_dir" >&2
        return 1
      fi

      /system/bin/mkdir -p "$_runtime_dir"
      /system/bin/chown "$_uid:$_gid" "$_runtime_dir"
      /system/bin/chmod 0700 "$_runtime_dir"

      # Shared by concurrent sessions of the same UID.
      # Never remove it on shell exit.
      export XDG_RUNTIME_DIR="$_runtime_dir"
    }

    # ==========================================================
    # Internal entry points (after chroot)
    # ==========================================================

    case "''${1-}" in
      --enter-root)
        shift

        trap - HUP

        export USER=root
        export LOGNAME=root
        export HOME=/root
        export SHELL=/usr/bin/nu

        setup_runtime_dir 0 0

        cd "$HOME"

        exec /usr/lib/login-inner "$@"
        ;;

      --enter-user)
        shift

        # Obtain UID and GID in a single stat invocation.
        _ids=$(/system/bin/stat -c '%u:%g' "$APP_DATA")
        uid=''${_ids%%:*}
        gid=''${_ids##*:}

        setup_runtime_dir "$uid" "$gid"

        export HOME=${userHome}
        export USER=${userName}
        export LOGNAME=${userName}
        export SHELL=/usr/bin/nu

        # 必须以 -i 交互模式启动，以正确重置被继承的信号状态，
        # 防止 su 遗留的 SIG_IGN 传入 Nushell(0.155.1)。
        #
        # 若信号状态未重置，终端挂断时 Nushell 可能不随父进程一同退出，
        # 而是脱离原进程生命周期，被 init 收养为孤儿进程。
        #
        # Android PTY 挂断时，可能同时上报 POLLIN 与 POLLHUP。
        # Nushell 依赖的 Crossterm 在处理这两类事件时存在缺陷：
        # read 返回 0（EOF）后，仍可能把 POLLIN 判定为“有数据可读”，
        # 形成 poll -> read(0) -> poll 的无等待、无延迟死循环。
        #
        # 该循环会持续占满 CPU，导致移动设备异常发热、快速耗电，
        # 且进程永不退出——危害远甚于内存泄漏。
        #
        # 此外，务必规范使用 exec：它会改变进程的信号状态（包括 trap
        # 捕获的信号），不当滥用可能会导致修复未按预期生效，陷入之前的递归空转 BUG 。
        #
        # 不使用 --keep-groups：原进程依赖 Android 原生身份与存储授权，
        # 其附加组不保证包含 Chroot 所需的 media_rw（1023）和 everybody（9997）。
        # 需显式指定附加组，否则连 cd /storage/emulated/0 都将 Permission denied.
        exec "$SET_PRIV" \
          --reuid "$uid" \
          --regid "$gid" \
          --groups 1023,3003,3004,2000,9997 \
          --bounding-set -all \
          -- /system/bin/sh -i -c '
            trap - HUP
            cd "$HOME"
            exec sh /usr/lib/login-inner "$@"
          ' login-inner "$@"
        ;;
    esac

    # ==========================================================
    # Host-side initialization
    # ==========================================================

    export USER=root
    export LOGNAME=root
    export HOME=/root

    export PROOT_TMP_DIR="$FILES_USR/tmp"
    export PROOT_L2S_DIR="$FILES_USR/.l2s"
    export TMPDIR="$FILES_USR/tmp"
    export PATH="$PATH:/system/bin"

    # Migrate before chroot so descendants inherit the application cgroup.
    move_to_app_cgroup

    # Prepare essential directories.
    /system/bin/mkdir -p "$FILES_USR/root" "$CHROOT_PATH"

    # ==========================================================
    # Mount helpers
    # ==========================================================

    ok() {
      printf '[\033[32m OK \033[0m] %s\n' "$*"
    }

    fail() {
      printf '[\033[31mFAIL\033[0m] %s\n' "$*"
    }

    mount_and_report() {
      _label="$1"
      shift

      if /system/bin/mount "$@" 2>/dev/null; then
        ok "$_label"
      else
        fail "$_label"
      fi

      # Preserve original behavior: report ordinary mount failures
      # without aborting the remaining initialization.
      return 0
    }

    # ==========================================================
    # Update runtime files
    # ==========================================================

    if ! /system/bin/pgrep proot-static >/dev/null 2>&1; then
      if [ -e "$FILES_USR/bin/.proot-static.new" ]; then
        /system/bin/mv \
          "$FILES_USR/bin/.proot-static.new" \
          "$FILES_USR/bin/proot-static"

        ok "proot-static updated"
      fi

      if [ -e "$FILES_USR/usr/lib/.login-inner.new" ]; then
        /system/bin/mv \
          "$FILES_USR/usr/lib/.login-inner.new" \
          "$FILES_USR/usr/lib/login-inner"

        ok "login-inner updated"
      fi
    fi

    # ==========================================================
    # Mount propagation
    # ==========================================================

    mount_and_report "root mount propagation -> rslave" --make-rslave /

    # ==========================================================
    # Android root directory filtering
    # ==========================================================

    # These directories are provided by Nix-on-Droid.
    # /dev remains mounted; only /dev/shm is replaced.
    is_nod_root_dir() {
      case "$1" in
        /nix/|/bin/|/etc/|/tmp/|/usr/)
          return 0
          ;;
        *)
          return 1
          ;;
      esac
    }

    # ==========================================================
    # Prepare mount targets
    # ==========================================================

    _targets="$CHROOT_PATH/root"

    # One directory scan without nested exclusion loops.
    for DIR in /*/; do
      is_nod_root_dir "$DIR" && continue
      _targets="$_targets $CHROOT_PATH/''${DIR#/}"
    done

    for DIR in nix bin etc tmp usr dev/shm; do
      _targets="$_targets $CHROOT_PATH/$DIR"
    done

    /system/bin/mkdir -p $_targets

    # ==========================================================
    # Bind Android root directories
    # ==========================================================

    for DIR in /*/; do
      is_nod_root_dir "$DIR" && continue

      TARGET="$CHROOT_PATH/''${DIR#/}"

      mount_and_report "$DIR -> $TARGET" \
        --rbind "$DIR" "$TARGET"
    done

    # ==========================================================
    # Bind Nix-on-Droid directories
    # ==========================================================

    for DIR in nix bin etc tmp usr dev/shm; do
      SOURCE="$FILES_USR/$DIR"
      TARGET="$CHROOT_PATH/$DIR"

      mount_and_report "$SOURCE -> $TARGET" \
        --rbind "$SOURCE" "$TARGET"
    done

    # ==========================================================
    # Bind root home
    # ==========================================================

    SOURCE="$FILES_USR/root"
    TARGET="$CHROOT_PATH/root"

    if ! /system/bin/mount --rbind "$SOURCE" "$TARGET" 2>/dev/null; then
      fail "$SOURCE -> $TARGET"
      exit 1
    fi

    ok "$SOURCE -> $TARGET"

    # ==========================================================
    # Select Chroot user
    # ==========================================================

    ENTRY_MODE=${if config.rootDroid.useRootInChroot then "root" else "user"}

    # ==========================================================
    # Final screen cleanup
    # ==========================================================

    # Clear startup output only after all initialization is complete.
    printf '\033[3J\033[2J\033[H' 2>/dev/null || true

    # ==========================================================
    # Enter Chroot
    # ==========================================================

    # Export directly instead of spawning an additional /usr/bin/env process.
    if [ "$ENTRY_MODE" = root ]; then
      export HOME=/root
      export USER=root
      export LOGNAME=root
      export SHELL=/usr/bin/nu

      exec /system/bin/chroot "$CHROOT_PATH" \
        /bin/login-chroot --enter-root "$@"
    else
      export HOME=${userHome}
      export USER=${userName}
      export LOGNAME=${userName}
      export SHELL=/usr/bin/nu

      exec /system/bin/chroot "$CHROOT_PATH" \
        /bin/login-chroot --enter-user "$@"
    fi
  '';

  # ============================================================
  # Login dispatcher
  # ============================================================

  login-dispatcher = pkgs.writeScript "login" ''
    #!/system/bin/sh
    set -eu

    # ROOTDROID_LOGIN_WRAPPER

    ROOT_LOGIN_CHROOT="${loginChrootPath}"
    ORIGINAL_LOGIN="${installationDir}/bin/login-proot"

    ENABLE_CHROOT="${if config.rootDroid.enableChroot then "true" else "false"}"

    if test "$ENABLE_CHROOT" != "true"; then
      exec "$ORIGINAL_LOGIN" "$@"
    fi

    if test "$(/system/bin/id -u)" = "0"; then
      exec "$ROOT_LOGIN_CHROOT" "$@"
    fi

    # su -c starts a command interpreter.
    # Use exec inside it to replace that interpreter
    # with login-chroot as soon as possible.
    exec /system/bin/su -c "exec '$ROOT_LOGIN_CHROOT'"
  '';

in
{
  options.rootDroid = {
    enableChroot = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable Chroot login instead of PRoot.";
    };

    useRootInChroot = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Use root instead of the normal user inside Chroot.";
    };
  };

  config = {
    environment.packages = with pkgs; [
      bash
      util-linux
      fake-sudo-pkg
      sweep-store-pkg
    ];

    build.activationAfter.install-root-scripts = ''
      set -eu

      ROOT_LOGIN_DIR="${installationDir}/bin"
      LOGIN_PATH="$ROOT_LOGIN_DIR/login"
      PROOT_LOGIN_PATH="$ROOT_LOGIN_DIR/login-proot"

      FILES_USR="${filesUsr}"
      LOGIN_CHROOT_PATH="$FILES_USR/bin/login-chroot"

      mkdir -p "$ROOT_LOGIN_DIR"
      mkdir -p "$FILES_USR/bin"

      if test -f "$LOGIN_PATH"; then
        if ! grep -q 'ROOTDROID_LOGIN_WRAPPER' "$LOGIN_PATH"; then
          echo "Preserving original PRoot login..."
          cp "$LOGIN_PATH" "$PROOT_LOGIN_PATH"
          chmod 755 "$PROOT_LOGIN_PATH"
        fi
      fi

      if ! test -x "$PROOT_LOGIN_PATH"; then
        echo "ERROR: Original PRoot login not found:"
        echo "  $PROOT_LOGIN_PATH"
        exit 1
      fi

      echo "Installing login-chroot..."
      cp ${login-chroot} "$LOGIN_CHROOT_PATH.tmp"
      chmod 755 "$LOGIN_CHROOT_PATH.tmp"
      mv "$LOGIN_CHROOT_PATH.tmp" "$LOGIN_CHROOT_PATH"

      echo "Installing login dispatcher..."
      cp ${login-dispatcher} "$LOGIN_PATH.tmp"
      chmod 755 "$LOGIN_PATH.tmp"
      mv "$LOGIN_PATH.tmp" "$LOGIN_PATH"

      echo
      echo "Root Chroot installation complete."
      echo
      echo "Installed:"
      echo "  $LOGIN_PATH"
      echo "  $PROOT_LOGIN_PATH"
      echo "  $LOGIN_CHROOT_PATH"
    '';
  };
}
