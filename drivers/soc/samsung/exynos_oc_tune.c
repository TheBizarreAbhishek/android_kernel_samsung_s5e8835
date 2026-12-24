// SPDX-License-Identifier: GPL-2.0
/*
 * Built-in safe SRAM overclocking and +5C thermal headroom tuner for
 * Exynos 1380 (s5e8835) when vendor modules load from vendor_boot.
 *
 * Boots at stock CPU/GPU/DSU clocks, stock GPU DVFS, stock thermals, and
 * stock voltage (0% margin) by default while keeping OC OPP steps exposed.
 * Userspace / Bizarre Kernel Companion can toggle OC domains live via:
 *   /sys/module/exynos_oc_tune/parameters/oc          (CPU 2.21/2.70 GHz)
 *   /sys/module/exynos_oc_tune/parameters/gpu_oc      (GPU 1053 MHz)
 *   /sys/module/exynos_oc_tune/parameters/dsu_oc      (DSU 1898 MHz)
 *   /sys/module/exynos_oc_tune/parameters/thermal_oc  (+5C BIG/LITTLE/G3D)
 * Or start fully overclocked at boot with cmdline: exynos_oc_tune.enable_oc=1
 */

#include <linux/cpufreq.h>
#include <linux/device.h>
#include <linux/errno.h>
#include <linux/init.h>
#include <linux/kernel.h>
#include <linux/module.h>
#include <linux/moduleparam.h>
#include <linux/mutex.h>
#include <linux/notifier.h>
#include <linux/of.h>
#include <linux/of_platform.h>
#include <linux/platform_device.h>
#include <linux/pm_qos.h>
#include <linux/slab.h>
#include <linux/string.h>
#include <linux/thermal.h>
#include <linux/types.h>
#include <linux/workqueue.h>

#include "cal-if/cmucal.h"

#define OC_CPUCL0_BOOT_KHZ	2002000U
#define OC_CPUCL1_BOOT_KHZ	2400000U
#define OC_CPUCL0_MAX_KHZ	2210000U
#define OC_CPUCL1_MAX_KHZ	2704000U

#define OC_DSU_BOOT_KHZ		1196000U
#define OC_DSU_MAX_KHZ		1898000U

#define OC_GPU_BOOT_KHZ		949000U
#define OC_GPU_MAX_KHZ		1053000U
#define OC_MIF_SAFE_MAX_KHZ	2093000U
#define OC_MFC_MAX_KHZ		666000U
#define OC_INT_MAX_KHZ		666000U
#define OC_MFC_HIGH_THRD_MB	1000000U

#define OC_ACME_CPUCL0_CAL_ID	0xb040002U
#define OC_ACME_CPUCL1_CAL_ID	0xb040003U

#define OC_GPU_DEFAULT_LIT_MIN	1069000U
#define OC_GPU_COLS		8U
#define OC_GPU_MAX_ROWS		32U
#define OC_GPU_POLLING_MS	12U
#define OC_GPU_HIGHSPEED_KHZ	754000U
#define OC_GPU_HIGHSPEED_LOAD	70U

/* Must match gpex_clock.h (mali_kbase.ko vendor module ABI). */
#define OC_GPU_CMD_MAX_LOCK	0
#define OC_GPU_CMD_MAX_UNLOCK	2
#define OC_GPU_LOCK_CLBOOST	3

#define OC_THERMAL_DELTA_MC	5000
#define OC_SWITCH_ON_MAX_MC	82000
#define OC_CONTROL_MAX_MC	95000
#define OC_INIT_MAX_RETRIES	15

static DEFINE_MUTEX(oc_lock);

static bool enable_oc;
module_param(enable_oc, bool, 0444);
MODULE_PARM_DESC(enable_oc, "Start with CPU/GPU/DSU OC, +5C thermals, and booster GPU governor on boot (default: 0 / stock)");

static bool oc;
static bool gpu_oc;
static bool dsu_oc;
static bool thermal_oc;

/* Dedicated CPU FREQ_QOS_MAX requests so userspace/daemons cannot bypass oc=0. */
struct oc_cpu_cluster {
	unsigned int cpu;
	u32 boot_khz;
	u32 max_khz;
	bool active;
	struct freq_qos_request req;
};

static struct oc_cpu_cluster oc_clusters[2] = {
	{ .cpu = 0, .boot_khz = OC_CPUCL0_BOOT_KHZ, .max_khz = OC_CPUCL0_MAX_KHZ },
	{ .cpu = 4, .boot_khz = OC_CPUCL1_BOOT_KHZ, .max_khz = OC_CPUCL1_MAX_KHZ },
};

/* Dedicated DSU DEV_PM_QOS_MAX_FREQUENCY request against exynos-dsufreq. */
static struct dev_pm_qos_request oc_dsu_max_qos;
static bool oc_dsu_qos_added;
static int oc_dsu_retries;

/* Mali GPU CLBOOST_LOCK state (unused for MAX_LOCK by stock mali_kbase.ko). */
static int (*oc_gpu_lock_fn)(int lock_command, int lock_type, int clock);
static int (*oc_gpu_get_max_fn)(void);
static bool oc_gpu_ready;
static int oc_gpu_retries;

/* Saved stock thermal trips per zone so thermal_oc can be toggled live. */
struct oc_thermal_trip_state {
	enum thermal_trip_type expected_type;
	int trip_idx;
	int min_cur;
	int max_cur;
	int hard_cap;
	bool saved;
	int orig_temp;
};

struct oc_thermal_zone_state {
	const char *name;
	struct oc_thermal_trip_state trips[2];
};

static struct oc_thermal_zone_state oc_thermal_zones[] = {
	{
		.name = "BIG",
		.trips = {
			{ THERMAL_TRIP_ACTIVE, 1, 60000, 77000, OC_SWITCH_ON_MAX_MC },
			{ THERMAL_TRIP_PASSIVE, 2, 75000, 89000, OC_CONTROL_MAX_MC },
		},
	},
	{
		.name = "LITTLE",
		.trips = {
			{ THERMAL_TRIP_ACTIVE, 1, 60000, 77000, OC_SWITCH_ON_MAX_MC },
			{ THERMAL_TRIP_PASSIVE, 2, 75000, 89000, OC_CONTROL_MAX_MC },
		},
	},
	{
		.name = "G3D",
		.trips = {
			{ THERMAL_TRIP_ACTIVE, 1, 60000, 77000, OC_SWITCH_ON_MAX_MC },
			{ THERMAL_TRIP_PASSIVE, 2, 75000, 89000, OC_CONTROL_MAX_MC },
		},
	},
};

static void oc_apply_cpu_caps_locked(bool enabled)
{
	unsigned int i;

	for (i = 0; i < ARRAY_SIZE(oc_clusters); i++) {
		struct oc_cpu_cluster *cl = &oc_clusters[i];
		u32 target = enabled ? cl->max_khz : cl->boot_khz;
		int ret;

		if (!cl->active)
			continue;

		ret = freq_qos_update_request(&cl->req, target);
		if (ret < 0)
			pr_warn("exynos_oc_tune: failed to update cpu%u max cap to %u kHz (%d)\n",
				cl->cpu, target, ret);
	}
}

static bool oc_apply_gpu_cap_locked(bool enabled)
{
	struct device_node *np;
	struct platform_device *pdev;
	int max_clk, ret;

	if (!oc_gpu_ready) {
		np = of_find_compatible_node(NULL, NULL, "arm,mali");
		if (!np)
			return false;

		pdev = of_find_device_by_node(np);
		of_node_put(np);
		if (!pdev)
			return false;

		if (!device_is_bound(&pdev->dev)) {
			put_device(&pdev->dev);
			return false;
		}
		put_device(&pdev->dev);

		oc_gpu_lock_fn = (void *)module_kallsyms_lookup_name(
			"mali_kbase:gpex_clock_lock_clock");
		oc_gpu_get_max_fn = (void *)module_kallsyms_lookup_name(
			"mali_kbase:gpex_clock_get_max_clock");
		if (!oc_gpu_lock_fn || !oc_gpu_get_max_fn) {
			pr_warn_once("exynos_oc_tune: mali_kbase clock lock symbols not found\n");
			return true;
		}

		max_clk = oc_gpu_get_max_fn();
		if (max_clk < (int)OC_GPU_BOOT_KHZ)
			return false;

		oc_gpu_ready = true;
	}

	if (!oc_gpu_lock_fn)
		return true;

	if (enabled)
		ret = oc_gpu_lock_fn(OC_GPU_CMD_MAX_UNLOCK, OC_GPU_LOCK_CLBOOST, 0);
	else
		ret = oc_gpu_lock_fn(OC_GPU_CMD_MAX_LOCK, OC_GPU_LOCK_CLBOOST,
				     OC_GPU_BOOT_KHZ);

	if (ret)
		pr_warn("exynos_oc_tune: failed to %s GPU cap (%d)\n",
			enabled ? "unlock" : "apply stock", ret);
	else
		pr_info("exynos_oc_tune: GPU max %s (%u kHz)\n",
			enabled ? "unlocked" : "capped to stock",
			enabled ? OC_GPU_MAX_KHZ : OC_GPU_BOOT_KHZ);

	return true;
}

static bool oc_apply_dsu_cap_locked(bool enabled)
{
	u32 target = enabled ? OC_DSU_MAX_KHZ : OC_DSU_BOOT_KHZ;
	int ret;

	if (!oc_dsu_qos_added) {
		struct device_node *np;
		struct platform_device *pdev;

		np = of_find_compatible_node(NULL, NULL, "samsung,exynos-dsufreq");
		if (!np)
			return false;

		pdev = of_find_device_by_node(np);
		of_node_put(np);
		if (!pdev)
			return false;

		if (!device_is_bound(&pdev->dev)) {
			put_device(&pdev->dev);
			return false;
		}

		ret = dev_pm_qos_add_request(&pdev->dev, &oc_dsu_max_qos,
					     DEV_PM_QOS_MAX_FREQUENCY, target);
		if (ret < 0) {
			put_device(&pdev->dev);
			pr_warn("exynos_oc_tune: dev_pm_qos_add_request failed for DSU (%d)\n",
				ret);
			return false;
		}

		/* Keep device reference while oc_dsu_max_qos is registered. */
		oc_dsu_qos_added = true;
		pr_info("exynos_oc_tune: DSU max %s (%u kHz)\n",
			enabled ? "unlocked" : "capped to stock", target);
		return true;
	}

	ret = dev_pm_qos_update_request(&oc_dsu_max_qos, target);
	if (ret < 0)
		pr_warn("exynos_oc_tune: failed to update DSU max cap to %u kHz (%d)\n",
			target, ret);
	else
		pr_info("exynos_oc_tune: DSU max %s (%u kHz)\n",
			enabled ? "unlocked" : "capped to stock", target);

	return true;
}

static int oc_thermal_retries;

static bool oc_apply_thermal_zones_locked(bool enabled)
{
	unsigned int i, j;
	bool all_saved = true;

	for (i = 0; i < ARRAY_SIZE(oc_thermal_zones); i++) {
		struct oc_thermal_zone_state *zs = &oc_thermal_zones[i];
		struct thermal_zone_device *tz;
		bool changed = false;

		tz = thermal_zone_get_zone_by_name(zs->name);
		if (IS_ERR(tz) || !tz->ops ||
		    !tz->ops->get_trip_temp || !tz->ops->set_trip_temp) {
			all_saved = false;
			continue;
		}

		for (j = 0; j < ARRAY_SIZE(zs->trips); j++) {
			struct oc_thermal_trip_state *ts = &zs->trips[j];
			enum thermal_trip_type type;
			int cur_temp, target;

			if (!ts->saved) {
				if (tz->ops->get_trip_type &&
				    (tz->ops->get_trip_type(tz, ts->trip_idx, &type) ||
				     type != ts->expected_type)) {
					all_saved = false;
					continue;
				}

				if (tz->ops->get_trip_temp(tz, ts->trip_idx, &cur_temp)) {
					all_saved = false;
					continue;
				}

				if (cur_temp < ts->min_cur || cur_temp > ts->max_cur) {
					all_saved = false;
					continue;
				}

				ts->orig_temp = cur_temp;
				ts->saved = true;
			} else if (tz->ops->get_trip_temp(tz, ts->trip_idx, &cur_temp)) {
				continue;
			}

			target = enabled ? min(ts->orig_temp + OC_THERMAL_DELTA_MC,
					       ts->hard_cap)
					 : ts->orig_temp;
			if (target == cur_temp)
				continue;

			if (!tz->ops->set_trip_temp(tz, ts->trip_idx, target))
				changed = true;
		}

		if (changed) {
			thermal_zone_device_update(tz, THERMAL_EVENT_UNSPECIFIED);
			pr_info("exynos_oc_tune: %s thermal trips %s\n",
				zs->name, enabled ? "raised (+5C)" : "restored to stock");
		}
	}

	return all_saved;
}

static int oc_param_set(const char *val, const struct kernel_param *kp)
{
	int ret;

	mutex_lock(&oc_lock);
	ret = param_set_bool(val, kp);
	if (!ret) {
		oc_apply_cpu_caps_locked(oc);
		pr_info("exynos_oc_tune: runtime CPU OC %s\n",
			oc ? "enabled (2.21/2.70 GHz)" : "disabled (stock 2.00/2.40 GHz)");
	}
	mutex_unlock(&oc_lock);
	return ret;
}

static int gpu_oc_param_set(const char *val, const struct kernel_param *kp)
{
	int ret;

	mutex_lock(&oc_lock);
	ret = param_set_bool(val, kp);
	if (!ret)
		oc_apply_gpu_cap_locked(gpu_oc);
	mutex_unlock(&oc_lock);
	return ret;
}

static int dsu_oc_param_set(const char *val, const struct kernel_param *kp)
{
	int ret;

	mutex_lock(&oc_lock);
	ret = param_set_bool(val, kp);
	if (!ret)
		oc_apply_dsu_cap_locked(dsu_oc);
	mutex_unlock(&oc_lock);
	return ret;
}

static int thermal_oc_param_set(const char *val, const struct kernel_param *kp)
{
	int ret;

	mutex_lock(&oc_lock);
	ret = param_set_bool(val, kp);
	if (!ret)
		oc_apply_thermal_zones_locked(thermal_oc);
	mutex_unlock(&oc_lock);
	return ret;
}

static const struct kernel_param_ops oc_param_ops = {
	.set = oc_param_set,
	.get = param_get_bool,
};
module_param_cb(oc, &oc_param_ops, &oc, 0644);
MODULE_PARM_DESC(oc, "Runtime CPU OC toggle: 1=2.21/2.70GHz, 0=stock 2.00/2.40GHz");

static const struct kernel_param_ops gpu_oc_param_ops = {
	.set = gpu_oc_param_set,
	.get = param_get_bool,
};
module_param_cb(gpu_oc, &gpu_oc_param_ops, &gpu_oc, 0644);
MODULE_PARM_DESC(gpu_oc, "Runtime GPU OC toggle: 1=1053MHz, 0=stock 949MHz");

static const struct kernel_param_ops dsu_oc_param_ops = {
	.set = dsu_oc_param_set,
	.get = param_get_bool,
};
module_param_cb(dsu_oc, &dsu_oc_param_ops, &dsu_oc, 0644);
MODULE_PARM_DESC(dsu_oc, "Runtime DSU OC toggle: 1=1898MHz, 0=stock 1196MHz");

static const struct kernel_param_ops thermal_oc_param_ops = {
	.set = thermal_oc_param_set,
	.get = param_get_bool,
};
module_param_cb(thermal_oc, &thermal_oc_param_ops, &thermal_oc, 0644);
MODULE_PARM_DESC(thermal_oc, "Runtime +5C thermal headroom toggle: 1=+5C, 0=stock");

static int oc_update_dt_raw(struct device_node *np, const char *name,
			    void *value, int length)
{
	struct property *prop;
	int ret;

	if (!value)
		return -ENOMEM;

	prop = kzalloc(sizeof(*prop), GFP_KERNEL);
	if (!prop) {
		kfree(value);
		return -ENOMEM;
	}

	prop->name = kstrdup(name, GFP_KERNEL);
	if (!prop->name) {
		kfree(value);
		kfree(prop);
		return -ENOMEM;
	}

	prop->value = value;
	prop->length = length;

	ret = of_update_property(np, prop);
	if (ret) {
		kfree(prop->name);
		kfree(value);
		kfree(prop);
	}
	return ret;
}

static int oc_update_dt_u32_array(struct device_node *np, const char *name,
				  const u32 *vals, size_t count)
{
	__be32 *be_vals;
	size_t i;

	be_vals = kcalloc(count, sizeof(*be_vals), GFP_KERNEL);
	if (!be_vals)
		return -ENOMEM;

	for (i = 0; i < count; i++)
		be_vals[i] = cpu_to_be32(vals[i]);

	return oc_update_dt_raw(np, name, be_vals, count * sizeof(*be_vals));
}

static int oc_update_dt_string(struct device_node *np, const char *name,
			       const char *val)
{
	char *copy = kstrdup(val, GFP_KERNEL);

	return oc_update_dt_raw(np, name, copy, copy ? strlen(copy) + 1 : 0);
}

/*
 * Prepend the SRAM-native 1053 MHz G3D step into the in-memory Mali DT node
 * before mali_kbase.ko probes, keeping MIF capped at the LPDDR4X 2093 MHz limit.
 * Stock governor, polling, and 221-949 MHz thresholds remain untouched unless
 * enable_oc=1; runtime gpu_oc=0 holds CLBOOST_LOCK at 949 MHz until enabled.
 */
static void __init oc_tune_gpu_dt(void)
{
	struct device_node *np;
	u32 gpu_max = 0;
	u32 size[2] = { 0, 0 };
	u32 *new_table = NULL;
	u32 rows, cols, total, new_total, row;
	u32 new_size[2];
	u32 max_val = OC_GPU_MAX_KHZ;
	const u32 polling = OC_GPU_POLLING_MS;
	const u32 interactive[3] = {
		OC_GPU_HIGHSPEED_KHZ, OC_GPU_HIGHSPEED_LOAD, 0
	};
	int ret;

	np = of_find_compatible_node(NULL, NULL, "arm,mali");
	if (!np)
		return;

	if (of_property_read_u32(np, "gpu_max_clock", &gpu_max) ||
	    gpu_max >= OC_GPU_MAX_KHZ)
		goto out;

	if (of_property_read_u32_array(np, "gpu_dvfs_table_size", size, 2))
		goto out;

	rows = size[0];
	cols = size[1];
	if (cols != OC_GPU_COLS || rows == 0 || rows >= OC_GPU_MAX_ROWS)
		goto out;

	total = rows * cols;
	new_total = (rows + 1) * cols;
	new_table = kcalloc(new_total, sizeof(*new_table), GFP_KERNEL);
	if (!new_table)
		goto out;

	if (of_property_read_u32_array(np, "gpu_dvfs_table",
				       new_table + cols, total))
		goto out;

	if (new_table[cols] >= OC_GPU_MAX_KHZ)
		goto out;

	/* New top GPU step: 1053 MHz with 82% down / 100% up thresholds. */
	new_table[0] = OC_GPU_MAX_KHZ;
	new_table[1] = 82;
	new_table[2] = 100;
	new_table[3] = 5;
	new_table[4] = OC_MIF_SAFE_MAX_KHZ;
	new_table[5] = OC_GPU_DEFAULT_LIT_MIN;
	new_table[6] = 0;
	new_table[7] = 0;

	/* Allow 949 MHz -> 1053 MHz when gpu_oc=1 (blocked while capped at 949 MHz). */
	if (new_table[cols + 2] >= 100)
		new_table[cols + 2] = 95;

	/* Keep mid-step DVFS thresholds strictly stock unless enable_oc=1. */
	if (enable_oc) {
		for (row = 1; row <= rows; row++) {
			u32 *rowp = new_table + row * cols;

			if (rowp[0] < 552000U && rowp[2] > 75U)
				rowp[2] = 75U;
			else if (rowp[0] <= 650000U && rowp[2] > 82U)
				rowp[2] = 82U;
		}
	}

	new_size[0] = rows + 1;
	new_size[1] = cols;

	ret = oc_update_dt_u32_array(np, "gpu_dvfs_table", new_table, new_total);
	if (!ret)
		ret = oc_update_dt_u32_array(np, "gpu_dvfs_table_size", new_size, 2);
	if (!ret)
		ret = oc_update_dt_u32_array(np, "gpu_max_clock", &max_val, 1);

	if (ret) {
		pr_warn("exynos_oc_tune: failed to expose G3D %u kHz in DT (%d)\n",
			OC_GPU_MAX_KHZ, ret);
		goto out;
	}

	if (enable_oc) {
		if (oc_update_dt_u32_array(np, "gpu_dvfs_polling_time", &polling, 1) ||
		    oc_update_dt_u32_array(np, "interactive_info", interactive, 3) ||
		    oc_update_dt_string(np, "governor", "booster"))
			pr_warn("exynos_oc_tune: failed to apply responsive GPU DVFS DT props\n");
	}

	pr_info("exynos_oc_tune: exposed G3D %u kHz in DT (boot_cap=%s, gov=%s)\n",
		OC_GPU_MAX_KHZ, gpu_oc ? "off" : "949000 kHz",
		enable_oc ? "booster" : "stock");

out:
	kfree(new_table);
	of_node_put(np);
}

/* Expose 1898 MHz DSU OPP in exynos-dsufreq DT before exynos_dsufreq.ko probes. */
static void __init oc_tune_dsufreq_dt(void)
{
	struct device_node *np;
	u32 cur_max = 0;
	const u32 target = OC_DSU_MAX_KHZ;

	np = of_find_compatible_node(NULL, NULL, "samsung,exynos-dsufreq");
	if (!np)
		return;

	if (!of_property_read_u32(np, "max-freq", &cur_max) && cur_max < target) {
		if (!oc_update_dt_u32_array(np, "max-freq", &target, 1))
			pr_info("exynos_oc_tune: exposed DSU %u kHz in DT (was %u kHz)\n",
				target, cur_max);
	}

	of_node_put(np);
}

/* Lift top-app fclamp ceilings from 2002/2400 MHz to 2210/2704 MHz for runtime oc=1. */
static void __init oc_tune_fclamp_dt(void)
{
	struct device_node *np = NULL;
	u32 freqs[2];
	const u32 target[2] = { OC_CPUCL0_MAX_KHZ, OC_CPUCL1_MAX_KHZ };

	for_each_node_by_name(np, "fclamp") {
		if (of_property_read_u32_array(np, "max-freq", freqs, 2))
			continue;
		if (freqs[0] == OC_CPUCL0_BOOT_KHZ && freqs[1] == OC_CPUCL1_BOOT_KHZ)
			oc_update_dt_u32_array(np, "max-freq", target, 2);
	}
}

static void __init oc_patch_ufcc_limit_table(struct device_node *limits_np,
					     const char *child_name,
					     bool is_min)
{
	static const u32 oc_freqs[] = {
		OC_CPUCL1_MAX_KHZ, 2688000U, 2592000U, 2496000U
	};
	struct device_node *np;
	u32 *buf;
	int n, extra, new_n, i;
	bool changed = false;

	np = of_get_child_by_name(limits_np, child_name);
	if (!np)
		return;

	n = of_property_count_u32_elems(np, "table");
	if (n <= 0 || (n % 5) != 0 || n > 512)
		goto out_put;

	extra = ARRAY_SIZE(oc_freqs);
	buf = kcalloc(n + extra * 5, sizeof(u32), GFP_KERNEL);
	if (!buf)
		goto out_put;

	if (of_property_read_u32_array(np, "table", buf + extra * 5, n))
		goto out_free;

	/* Avoid double-prepending if already patched. */
	if (buf[extra * 5] >= 2496000U) {
		memmove(buf, buf + extra * 5, n * sizeof(u32));
		extra = 0;
	} else {
		changed = true;
	}

	new_n = n + extra * 5;
	for (i = 0; i < extra; i++) {
		u32 *row = &buf[i * 5];

		row[0] = oc_freqs[i];
		row[1] = oc_freqs[i];
		row[2] = OC_CPUCL0_MAX_KHZ;
		row[3] = is_min ? 2U : 0U;
		row[4] = is_min ? 1U : 0U;
	}

	/* Replace obsolete 2002 MHz LITTLE ceiling (snaps down to 1920 in max-limit). */
	for (i = extra * 5; i < new_n; i += 5) {
		if (buf[i + 2] == OC_CPUCL0_BOOT_KHZ) {
			buf[i + 2] = is_min ? 2016000U : OC_CPUCL0_MAX_KHZ;
			changed = true;
		}
	}

	if (changed)
		oc_update_dt_u32_array(np, "table", buf, new_n);

out_free:
	kfree(buf);
out_put:
	of_node_put(np);
}

/* Unlock exynos-ufcc tables up to 2704/2210 MHz before exynos_ufcc.ko probes. */
static void __init oc_tune_ufcc_dt(void)
{
	struct device_node *ufcc_np, *ufc_np, *limits_np;

	ufcc_np = of_find_compatible_node(NULL, NULL, "samsung,exynos-ufcc");
	if (!ufcc_np)
		return;

	ufc_np = of_get_child_by_name(ufcc_np, "ufc");
	limits_np = ufc_np ? of_get_child_by_name(ufc_np, "limits") : NULL;
	if (limits_np) {
		oc_patch_ufcc_limit_table(limits_np, "max-limit", false);
		oc_patch_ufcc_limit_table(limits_np, "min-limit", true);
		of_node_put(limits_np);
	}
	of_node_put(ufc_np);
	of_node_put(ufcc_np);
}

static void __init oc_patch_mfc_variant(struct device_node *mfc_np,
					const char *table_name,
					const char *variant_name)
{
	static const struct {
		const char *prop;
		u32 target;
	} mfc_props[] = {
		{ "freq_mfc", OC_MFC_MAX_KHZ },
		{ "freq_int", OC_INT_MAX_KHZ },
		{ "freq_mif", OC_MIF_SAFE_MAX_KHZ },
	};
	struct device_node *tbl_np, *var_np;
	u32 thrd = 0, cur = 0;
	unsigned int i;
	bool changed = false;

	tbl_np = of_get_child_by_name(mfc_np, table_name);
	var_np = tbl_np ? of_get_child_by_name(tbl_np, variant_name) : NULL;
	if (!var_np)
		goto out;

	if (of_property_read_u32(var_np, "thrd_mb", &thrd) ||
	    thrd < OC_MFC_HIGH_THRD_MB)
		goto out;

	for (i = 0; i < ARRAY_SIZE(mfc_props); i++) {
		u32 val = mfc_props[i].target;

		if (of_property_read_u32(var_np, mfc_props[i].prop, &cur))
			continue;
		if (cur < val &&
		    !oc_update_dt_u32_array(var_np, mfc_props[i].prop, &val, 1))
			changed = true;
	}

	if (changed)
		pr_info("exynos_oc_tune: raised %s/%s to MFC=%u INT=%u MIF=%u kHz\n",
			table_name, variant_name, OC_MFC_MAX_KHZ,
			OC_INT_MAX_KHZ, OC_MIF_SAFE_MAX_KHZ);

out:
	of_node_put(var_np);
	of_node_put(tbl_np);
}

/* Ensure 4K60/high-MB MFC encode & decode use 666 MHz MFC/INT and 2093 MHz MIF. */
static void __init oc_tune_mfc_dt(void)
{
	static const char * const targets[][2] = {
		{ "mfc_encoder_qos_table", "mfc_e_qos_variant_2" },
		{ "mfc_default_qos_table", "mfc_d_qos_variant_2" },
	};
	struct device_node *mfc_np;
	unsigned int i;

	mfc_np = of_find_compatible_node(NULL, NULL, "samsung,exynos-mfc-core");
	if (!mfc_np)
		return;

	for (i = 0; i < ARRAY_SIZE(targets); i++)
		oc_patch_mfc_variant(mfc_np, targets[i][0], targets[i][1]);

	of_node_put(mfc_np);
}

/* Upgrade all is_dvfs table0 *_cpu masks to 0-7 and ensure FHD/UHD M2M & UHD60 QoS. */
static void __init oc_tune_is_dvfs_dt(void)
{
	static const char * const uhd60_prefixes[] = {
		"rear_single_video_uhd60_",
		"rear_single_video_uhd60_hf_",
	};
	static const char * const fhd_uhd30_prefixes[] = {
		"rear_single_video_fhd30_",
		"rear_single_video_fhd60_",
		"rear_single_video_uhd30_",
	};
	static const struct {
		const char *suffix;
		u32 val;
	} uhd60_specs[] = {
		{ "cam", 0U },
		{ "isp", 0U },
		{ "m2m", 0U },
		{ "mif", 0U },
		{ "hpg", 6U },
	};
	struct device_node *is_np, *dvfs_np, *tbl_np;
	struct property *pp;
	const char *cpu_props[64];
	unsigned int p, i, n_cpu = 0;
	bool changed = false;

	is_np = of_find_compatible_node(NULL, NULL, "samsung,exynos-is");
	dvfs_np = is_np ? of_get_child_by_name(is_np, "is_dvfs") : NULL;
	tbl_np = dvfs_np ? of_get_child_by_name(dvfs_np, "table0") : NULL;
	if (!tbl_np)
		goto out;

	for (p = 0; p < ARRAY_SIZE(uhd60_prefixes); p++) {
		char prop_name[64];
		const char *cur_str = NULL;

		for (i = 0; i < ARRAY_SIZE(uhd60_specs); i++) {
			u32 val = uhd60_specs[i].val;

			snprintf(prop_name, sizeof(prop_name), "%s%s",
				 uhd60_prefixes[p], uhd60_specs[i].suffix);
			if (of_find_property(tbl_np, prop_name, NULL))
				continue;
			if (!oc_update_dt_u32_array(tbl_np, prop_name, &val, 1))
				changed = true;
		}

		snprintf(prop_name, sizeof(prop_name), "%scpu", uhd60_prefixes[p]);
		if (of_property_read_string(tbl_np, prop_name, &cur_str) &&
		    !oc_update_dt_string(tbl_np, prop_name, "0-7"))
			changed = true;
	}

	for (p = 0; p < ARRAY_SIZE(fhd_uhd30_prefixes); p++) {
		char prop_name[64];
		u32 m2m_lv = 1U;

		snprintf(prop_name, sizeof(prop_name), "%sm2m", fhd_uhd30_prefixes[p]);
		if (!of_find_property(tbl_np, prop_name, NULL) &&
		    !oc_update_dt_u32_array(tbl_np, prop_name, &m2m_lv, 1))
			changed = true;
	}

	/* Collect all *_cpu properties first so of_update_property cannot alias traversal. */
	for_each_property_of_node(tbl_np, pp) {
		size_t len;

		if (!pp->name || n_cpu >= ARRAY_SIZE(cpu_props))
			continue;
		len = strlen(pp->name);
		if (len < 4 || strcmp(pp->name + len - 4, "_cpu") != 0)
			continue;
		if (pp->value && strcmp((const char *)pp->value, "0-3") == 0)
			cpu_props[n_cpu++] = pp->name;
	}
	for (i = 0; i < n_cpu; i++) {
		if (!oc_update_dt_string(tbl_np, cpu_props[i], "0-7"))
			changed = true;
	}

	if (changed)
		pr_info("exynos_oc_tune: applied all-core is_dvfs & UHD60/M2M tuning in DT\n");

out:
	of_node_put(tbl_np);
	of_node_put(dvfs_np);
	of_node_put(is_np);
}

/*
 * Keep exynos-acme's 40-second boot QoS lock at stock max clocks (2002/2400 MHz)
 * so early coldboot/dex2oat does not pin all cores to OC clocks during boot.
 */
static void __init oc_tune_acme_boot_dt(void)
{
	struct device_node *acme_np, *dom_np;
	bool changed = false;

	acme_np = of_find_compatible_node(NULL, NULL, "samsung,exynos-acme");
	if (!acme_np)
		return;

	for_each_child_of_node(acme_np, dom_np) {
		u32 cal_id = 0, boot_qos;

		if (of_property_read_u32(dom_np, "cal-id", &cal_id))
			continue;

		if (cal_id == OC_ACME_CPUCL0_CAL_ID)
			boot_qos = OC_CPUCL0_BOOT_KHZ;
		else if (cal_id == OC_ACME_CPUCL1_CAL_ID)
			boot_qos = OC_CPUCL1_BOOT_KHZ;
		else
			continue;

		if (of_find_property(dom_np, "pm_qos-booting", NULL))
			continue;

		if (!oc_update_dt_u32_array(dom_np, "pm_qos-booting", &boot_qos, 1))
			changed = true;
	}

	if (changed)
		pr_info("exynos_oc_tune: capped exynos-acme boot QoS to %u/%u kHz\n",
			OC_CPUCL0_BOOT_KHZ, OC_CPUCL1_BOOT_KHZ);

	of_node_put(acme_np);
}

static void oc_unlock_cmupmucal_vclk(void)
{
	unsigned long list_addr, size_addr;
	struct vclk *vclk_list;
	unsigned int vclk_size;

	list_addr = module_kallsyms_lookup_name("cmupmucal:acpm_vclk_list");
	size_addr = module_kallsyms_lookup_name("cmupmucal:acpm_vclk_size");
	if (!list_addr || !size_addr)
		return;

	vclk_list = (struct vclk *)list_addr;
	vclk_size = READ_ONCE(*(unsigned int *)size_addr);

	if (vclk_size < 9 ||
	    vclk_list[2].id != (ACPM_VCLK_TYPE | 2) ||
	    vclk_list[3].id != (ACPM_VCLK_TYPE | 3) ||
	    vclk_list[4].id != (ACPM_VCLK_TYPE | 4) ||
	    vclk_list[8].id != (ACPM_VCLK_TYPE | 8)) {
		pr_warn("exynos_oc_tune: unexpected vclk layout, skipping CPU/GPU/DSU unlock\n");
		return;
	}

	if (vclk_list[2].max_freq == OC_CPUCL0_MAX_KHZ &&
	    vclk_list[3].max_freq == OC_CPUCL1_MAX_KHZ &&
	    vclk_list[4].max_freq >= OC_DSU_MAX_KHZ &&
	    vclk_list[8].max_freq == OC_GPU_MAX_KHZ)
		return;

	if (vclk_list[2].max_freq < 1500000U || vclk_list[2].max_freq > OC_CPUCL0_MAX_KHZ ||
	    vclk_list[3].max_freq < 2000000U || vclk_list[3].max_freq > OC_CPUCL1_MAX_KHZ ||
	    vclk_list[8].max_freq < 800000U  || vclk_list[8].max_freq > OC_GPU_MAX_KHZ) {
		pr_warn("exynos_oc_tune: unexpected stock max_freq values, skipping unlock\n");
		return;
	}

	vclk_list[2].max_freq = OC_CPUCL0_MAX_KHZ;
	vclk_list[3].max_freq = OC_CPUCL1_MAX_KHZ;
	if (vclk_list[4].max_freq < OC_DSU_MAX_KHZ)
		vclk_list[4].max_freq = OC_DSU_MAX_KHZ;
	vclk_list[8].max_freq = OC_GPU_MAX_KHZ;

	pr_info("exynos_oc_tune: exposed SRAM limits LITTLE=%u BIG=%u DSU=%u G3D=%u kHz\n",
		vclk_list[2].max_freq, vclk_list[3].max_freq,
		vclk_list[4].max_freq, vclk_list[8].max_freq);
}

static void oc_dsu_work_fn(struct work_struct *work)
{
	bool ready;

	mutex_lock(&oc_lock);
	ready = oc_apply_dsu_cap_locked(dsu_oc);
	if (!ready && oc_dsu_retries < OC_INIT_MAX_RETRIES) {
		oc_dsu_retries++;
		schedule_delayed_work(to_delayed_work(work), HZ);
	}
	mutex_unlock(&oc_lock);
}

static void oc_gpu_work_fn(struct work_struct *work)
{
	bool ready;

	mutex_lock(&oc_lock);
	ready = oc_apply_gpu_cap_locked(gpu_oc);
	if (!ready && oc_gpu_retries < OC_INIT_MAX_RETRIES) {
		oc_gpu_retries++;
		schedule_delayed_work(to_delayed_work(work), HZ);
	}
	mutex_unlock(&oc_lock);
}

static void oc_thermal_work_fn(struct work_struct *work)
{
	bool all_saved;

	mutex_lock(&oc_lock);
	all_saved = oc_apply_thermal_zones_locked(thermal_oc);
	if (!all_saved && oc_thermal_retries < OC_INIT_MAX_RETRIES) {
		oc_thermal_retries++;
		schedule_delayed_work(to_delayed_work(work), HZ);
	}
	mutex_unlock(&oc_lock);
}

static DECLARE_DELAYED_WORK(oc_dsu_work, oc_dsu_work_fn);
static DECLARE_DELAYED_WORK(oc_gpu_work, oc_gpu_work_fn);
static DECLARE_DELAYED_WORK(oc_thermal_work, oc_thermal_work_fn);

static int oc_module_notify(struct notifier_block *nb,
			    unsigned long action, void *data)
{
	struct module *mod = data;

	if (!mod)
		return NOTIFY_DONE;

	if (strcmp(mod->name, "cmupmucal") == 0) {
		if (action == MODULE_STATE_LIVE)
			oc_unlock_cmupmucal_vclk();
	} else if ((strcmp(mod->name, "exynos_acme") == 0 ||
		    strcmp(mod->name, "exynos_dsufreq") == 0 ||
		    strcmp(mod->name, "mali_kbase") == 0) &&
		   action == MODULE_STATE_COMING) {
		oc_unlock_cmupmucal_vclk();
	} else if (strcmp(mod->name, "exynos_dsufreq") == 0 &&
		   action == MODULE_STATE_LIVE) {
		schedule_delayed_work(&oc_dsu_work, 0);
	} else if (strcmp(mod->name, "mali_kbase") == 0 &&
		   action == MODULE_STATE_LIVE) {
		schedule_delayed_work(&oc_gpu_work, 0);
	} else if (strcmp(mod->name, "exynos_thermal_v2") == 0 &&
		   action == MODULE_STATE_LIVE) {
		schedule_delayed_work(&oc_thermal_work, HZ);
	}

	return NOTIFY_DONE;
}

static struct notifier_block oc_module_nb = {
	.notifier_call = oc_module_notify,
	.priority = INT_MAX,
};

static int oc_cpufreq_policy_notify(struct notifier_block *nb,
				    unsigned long val, void *data)
{
	struct cpufreq_policy *policy = data;
	struct oc_cpu_cluster *cl = NULL;
	unsigned int i;
	int ret;

	if (!policy)
		return NOTIFY_DONE;

	for (i = 0; i < ARRAY_SIZE(oc_clusters); i++) {
		if (oc_clusters[i].cpu == policy->cpu) {
			cl = &oc_clusters[i];
			break;
		}
	}
	if (!cl)
		return NOTIFY_DONE;

	mutex_lock(&oc_lock);
	if (val == CPUFREQ_CREATE_POLICY) {
		u32 target = oc ? cl->max_khz : cl->boot_khz;

		if (!cl->active) {
			ret = freq_qos_add_request(&policy->constraints, &cl->req,
						   FREQ_QOS_MAX, target);
			if (ret < 0) {
				pr_warn("exynos_oc_tune: freq_qos_add_request failed for cpu%u (%d)\n",
					cl->cpu, ret);
			} else {
				cl->active = true;
				pr_info("exynos_oc_tune: cpu%u boot scaling_max set to %u kHz (OC %u kHz exposed)\n",
					policy->cpu, target, policy->cpuinfo.max_freq);
			}
		}
	} else if (val == CPUFREQ_REMOVE_POLICY) {
		if (cl->active) {
			freq_qos_remove_request(&cl->req);
			cl->active = false;
		}
	}
	mutex_unlock(&oc_lock);

	return NOTIFY_DONE;
}

static struct notifier_block oc_cpufreq_nb = {
	.notifier_call = oc_cpufreq_policy_notify,
};

static int __init exynos_oc_tune_init(void)
{
	int ret;

	if (enable_oc) {
		oc = true;
		gpu_oc = true;
		dsu_oc = true;
		thermal_oc = true;
	}

	oc_tune_acme_boot_dt();
	oc_tune_gpu_dt();
	oc_tune_dsufreq_dt();
	oc_tune_fclamp_dt();
	oc_tune_ufcc_dt();
	oc_tune_mfc_dt();
	oc_tune_is_dvfs_dt();

	/* Always register so runtime oc=0/1 toggles work cleanly even if enable_oc=1. */
	ret = cpufreq_register_notifier(&oc_cpufreq_nb, CPUFREQ_POLICY_NOTIFIER);
	if (ret)
		pr_warn("exynos_oc_tune: cpufreq_register_notifier failed (%d)\n", ret);

	ret = register_module_notifier(&oc_module_nb);
	if (ret)
		pr_warn("exynos_oc_tune: register_module_notifier failed (%d)\n", ret);

	return 0;
}
late_initcall(exynos_oc_tune_init);
