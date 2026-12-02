// SPDX-License-Identifier: GPL-2.0
/*
 * Author: andip71 (Lord Boeffla)
 *
 * Generic wakelock blocker via /sys/class/misc/boeffla_wakelock_blocker/wakelock_blocker.
 */

#include <linux/module.h>
#include <linux/kobject.h>
#include <linux/sysfs.h>
#include <linux/device.h>
#include <linux/miscdevice.h>
#include <linux/spinlock.h>
#include <linux/slab.h>
#include <linux/string.h>

#include "boeffla_wl_blocker.h"

static char list_wl[LENGTH_LIST_WL];
static char list_wl_search[LENGTH_LIST_WL];
static bool wl_blocker_active;
static DEFINE_SPINLOCK(wl_blocker_lock);

static void build_search_string(char *dst, const char *src, size_t dst_sz)
{
	size_t len = strlen(src);

	if (len == 0 || len + 3 > dst_sz) {
		dst[0] = '\0';
		return;
	}

	/* Wrap with semicolons so exact token match ";name;" cannot false-match substrings. */
	snprintf(dst, dst_sz, ";%s;", src);
}

bool boeffla_wl_is_blocked(const char *name)
{
	char needle[LENGTH_LIST_WL_SEARCH + 3];
	unsigned long flags;
	bool blocked = false;
	size_t len;

	if (!READ_ONCE(wl_blocker_active) || !name || !name[0])
		return false;

	len = strlen(name);
	if (len >= LENGTH_LIST_WL_SEARCH)
		return false;

	snprintf(needle, sizeof(needle), ";%s;", name);

	spin_lock_irqsave(&wl_blocker_lock, flags);
	if (wl_blocker_active && strstr(list_wl_search, needle))
		blocked = true;
	spin_unlock_irqrestore(&wl_blocker_lock, flags);

	return blocked;
}

static ssize_t wakelock_blocker_show(struct device *dev,
				     struct device_attribute *attr, char *buf)
{
	unsigned long flags;
	ssize_t ret;

	spin_lock_irqsave(&wl_blocker_lock, flags);
	ret = scnprintf(buf, PAGE_SIZE, "%s\n", list_wl);
	spin_unlock_irqrestore(&wl_blocker_lock, flags);

	return ret;
}

static ssize_t wakelock_blocker_store(struct device *dev,
				      struct device_attribute *attr,
				      const char *buf, size_t count)
{
	unsigned long flags;
	size_t len = min(count, sizeof(list_wl) - 1);
	char *tmp;

	tmp = kmalloc(LENGTH_LIST_WL, GFP_KERNEL);
	if (!tmp)
		return -ENOMEM;

	memcpy(tmp, buf, len);
	tmp[len] = '\0';
	strim(tmp);

	spin_lock_irqsave(&wl_blocker_lock, flags);
	strscpy(list_wl, tmp, sizeof(list_wl));
	build_search_string(list_wl_search, list_wl, sizeof(list_wl_search));
	WRITE_ONCE(wl_blocker_active, list_wl_search[0] != '\0');
	spin_unlock_irqrestore(&wl_blocker_lock, flags);

	kfree(tmp);
	return count;
}

static ssize_t version_show(struct device *dev,
			    struct device_attribute *attr, char *buf)
{
	return scnprintf(buf, PAGE_SIZE, "%s\n", BOEFFLA_WL_BLOCKER_VERSION);
}

static DEVICE_ATTR_RW(wakelock_blocker);
static DEVICE_ATTR_RO(version);

static struct attribute *boeffla_wl_blocker_attributes[] = {
	&dev_attr_wakelock_blocker.attr,
	&dev_attr_version.attr,
	NULL
};

static const struct attribute_group boeffla_wl_blocker_attr_group = {
	.attrs = boeffla_wl_blocker_attributes,
};

static struct miscdevice boeffla_wl_blocker_device = {
	.minor = MISC_DYNAMIC_MINOR,
	.name = "boeffla_wakelock_blocker",
};

static int __init boeffla_wl_blocker_init(void)
{
	int ret;

	ret = misc_register(&boeffla_wl_blocker_device);
	if (ret) {
		pr_err("boeffla_wl_blocker: misc_register failed (%d)\n", ret);
		return ret;
	}

	ret = sysfs_create_group(&boeffla_wl_blocker_device.this_device->kobj,
				 &boeffla_wl_blocker_attr_group);
	if (ret) {
		pr_err("boeffla_wl_blocker: sysfs_create_group failed (%d)\n", ret);
		misc_deregister(&boeffla_wl_blocker_device);
		return ret;
	}

	pr_info("boeffla_wl_blocker: initialized (v%s)\n", BOEFFLA_WL_BLOCKER_VERSION);
	return 0;
}
device_initcall(boeffla_wl_blocker_init);
