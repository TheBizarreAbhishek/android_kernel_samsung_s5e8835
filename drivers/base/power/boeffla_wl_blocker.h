/* SPDX-License-Identifier: GPL-2.0 */
/*
 * Author: andip71 (Lord Boeffla)
 * Adapted for Linux 5.15 / Exynos
 */

#ifndef _BOEFFLA_WL_BLOCKER_H
#define _BOEFFLA_WL_BLOCKER_H

#define BOEFFLA_WL_BLOCKER_VERSION	"1.1.0"
#define LENGTH_LIST_WL			4096
#define LENGTH_LIST_WL_SEARCH		64

bool boeffla_wl_is_blocked(const char *name);

#endif /* _BOEFFLA_WL_BLOCKER_H */
