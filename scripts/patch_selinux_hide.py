#!/usr/bin/env python3
"""Bind SUSFS fake_state to KernelSU's backup_sepolicy for all KSU variants."""
import pathlib
import sys

BIND_BLOCK = """\
#include <linux/rcupdate.h>
#include <linux/version.h>
#ifdef CONFIG_KSU_SUSFS
extern struct selinux_state fake_state;
#endif

static void ksu_bind_fake_state_to_backup(void)
{
#if defined(CONFIG_KSU_SUSFS) && (LINUX_VERSION_CODE >= KERNEL_VERSION(5, 10, 0) || defined(KSU_COMPAT_HAS_SELINUX_POLICY_STRUCT))
    if (!backup_sepolicy)
        return;
    memcpy(fake_state.policycap, selinux_state.policycap, sizeof(fake_state.policycap));
#ifdef CONFIG_SECURITY_SELINUX_DEVELOP
    fake_state.enforcing = true;
#endif
    fake_state.checkreqprot = selinux_state.checkreqprot;
    fake_state.android_netlink_route = selinux_state.android_netlink_route;
    fake_state.android_netlink_getneigh = selinux_state.android_netlink_getneigh;
    rcu_assign_pointer(fake_state.policy, backup_sepolicy);
    selinux_mark_initialized(&fake_state);
    pr_info("selinux_hide: fake_state bound to backup_sepolicy\\n");
#endif
}

static void ksu_clear_fake_state(void)
{
#ifdef CONFIG_KSU_SUSFS
    smp_store_release(&fake_state.initialized, false);
    rcu_assign_pointer(fake_state.policy, NULL);
    synchronize_rcu();
#endif
}
"""

def patch_susfs_variant(p: pathlib.Path) -> None:
    txt = p.read_text()
    if "ksu_bind_fake_state_to_backup" in txt or "fake_state bound to backup_sepolicy" in txt:
        print(f"OK: {p} already patched")
        return
    old_prep = "static void ksu_selinux_hide_prepare(void)\n{\n}"
    new_prep = BIND_BLOCK + "\nstatic void ksu_selinux_hide_prepare(void)\n{\n    ksu_bind_fake_state_to_backup();\n}"
    if old_prep not in txt:
        raise SystemExit(f"ksu_selinux_hide_prepare() pattern not found in {p}")
    txt = txt.replace(old_prep, new_prep, 1)

    old_unhook = "    access_write = NULL;\n}"
    new_unhook = "    ksu_clear_fake_state();\n    access_write = NULL;\n}"
    if old_unhook not in txt:
        raise SystemExit(f"access_write unhook pattern not found in {p}")
    txt = txt.replace(old_unhook, new_unhook, 1)
    p.write_text(txt)
    print(f"Patched {p} (susfs variant)")

def patch_standard_variant(p: pathlib.Path) -> None:
    txt = p.read_text()
    if "ksu_bind_fake_state_to_backup" in txt:
        print(f"OK: {p} already patched")
        return
    if "ksu_selinux_hide_enable()" not in txt or "backup_sepolicy" not in txt:
        print(f"SKIP: {p} does not use stubbed ksu_selinux_hide_enable()")
        return
    anchor = "static int ksu_selinux_hide_enable()"
    if anchor not in txt:
        raise SystemExit(f"anchor not found in {p}")
    txt = txt.replace(anchor, BIND_BLOCK + "\n" + anchor, 1)

    old_ret = (
        "        pr_err(\"no backup sepolicy available, please save feature and reboot to retry!\\n\");\n"
        "        return -EAGAIN;\n"
        "    }\n"
        "\n"
        "    return 0;\n"
    )
    new_ret = (
        "        pr_err(\"no backup sepolicy available, please save feature and reboot to retry!\\n\");\n"
        "        return -EAGAIN;\n"
        "    }\n"
        "    ksu_bind_fake_state_to_backup();\n"
        "\n"
        "    return 0;\n"
    )
    alt_ret = (
        "        pr_err(\"no backup sepolicy available, please save feature and reboot to retry!\\n\");\n"
        "        return -EAGAIN;\n"
        "    }\n"
    )
    if old_ret in txt:
        txt = txt.replace(old_ret, new_ret, 1)
    elif alt_ret in txt:
        txt = txt.replace(alt_ret, alt_ret + "    ksu_bind_fake_state_to_backup();\n", 1)
    else:
        raise SystemExit(f"ksu_selinux_hide_enable() return pattern not found in {p}")

    old_disable = "        if (ksu_selinux_hide_running) {\n            ksu_selinux_hide_running = false;\n        }"
    new_disable = "        if (ksu_selinux_hide_running) {\n            ksu_selinux_hide_running = false;\n            ksu_clear_fake_state();\n        }"
    if old_disable in txt:
        txt = txt.replace(old_disable, new_disable)

    old_exit = "    if (ksu_selinux_hide_running) {\n        ksu_selinux_hide_running = false;\n    }"
    new_exit = "    if (ksu_selinux_hide_running) {\n        ksu_selinux_hide_running = false;\n        ksu_clear_fake_state();\n    }"
    if old_exit in txt:
        txt = txt.replace(old_exit, new_exit)

    p.write_text(txt)
    print(f"Patched {p} (standard variant)")

def main() -> None:
    if len(sys.argv) < 2:
        raise SystemExit("usage: patch_selinux_hide.py <ksu_src_dir>")
    root = pathlib.Path(sys.argv[1])
    susfs_file = root / "kernel/feature/selinux_hide/selinux_hide_susfs.c"
    std_file = root / "kernel/feature/selinux_hide.c"
    if susfs_file.is_file():
        patch_susfs_variant(susfs_file)
    elif std_file.is_file():
        patch_standard_variant(std_file)
    else:
        print(f"SKIP: no selinux_hide source found under {root}")

if __name__ == "__main__":
    main()
