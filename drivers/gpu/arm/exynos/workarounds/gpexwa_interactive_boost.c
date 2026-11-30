// SPDX-License-Identifier: GPL-2.0

/*
 * (C) COPYRIGHT 2021 Samsung Electronics Inc. All rights reserved.
 *
 * This program is free software and is provided to you under the terms of the
 * GNU General Public License version 2 as published by the Free Software
 * Foundation, and any use by you of this program is subject to the terms
 * of such GNU licence.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program; if not, you can access it online at
 * http://www.gnu.org/licenses/gpl-2.0.html.
 */

/* Implements */
#include <gpexwa_interactive_boost.h>

/* Uses */
#include <gpexbe_devicetree.h>
#include <gpex_clock.h>
#include <linux/input.h>
#include <linux/slab.h>

#define BOOST_MAX_DURATION 5000
#define DELAY_DURATION_MS 100
#define TOUCH_BOOST_DURATION_MS 400
#define TOUCH_BOOST_COOLDOWN_MS 100
#define TOUCH_BOOST_FREQ_KHZ 552000

struct interactive_boost_info {
	ktime_t end_time;
	ktime_t last_touch_boost;
	struct delayed_work unset_work;
	struct work_struct set_work;
	spinlock_t spinlock;
	int clock;
	int duration;
	bool handler_registered;
} ib_info;

int gpexwa_interactive_boost_set(int duration)
{
	if (duration <= 0 || duration > BOOST_MAX_DURATION)
		return -EINVAL;

	ib_info.duration = duration;
	schedule_work(&ib_info.set_work);

	return 0;
}

static void work_interactive_boost_set(struct work_struct *data)
{
	unsigned long flags;

	spin_lock_irqsave(&ib_info.spinlock, flags);

	ib_info.end_time = ktime_add_ms(ktime_get(), ib_info.duration);
	gpex_clock_lock_clock(GPU_CLOCK_MIN_LOCK, INTERACTIVE_LOCK, ib_info.clock);
	mod_delayed_work(system_wq, &ib_info.unset_work, msecs_to_jiffies(ib_info.duration));

	spin_unlock_irqrestore(&ib_info.spinlock, flags);
}

static void work_interactive_boost_unset(struct work_struct *data)
{
	unsigned long flags;

	spin_lock_irqsave(&ib_info.spinlock, flags);

	if (ktime_after(ktime_get(), ib_info.end_time))
		gpex_clock_lock_clock(GPU_CLOCK_MIN_UNLOCK, INTERACTIVE_LOCK, 0);
	else
		schedule_delayed_work(&ib_info.unset_work, msecs_to_jiffies(DELAY_DURATION_MS));

	spin_unlock_irqrestore(&ib_info.spinlock, flags);
}

static void gpu_touch_boost_event(struct input_handle *handle,
				  unsigned int type, unsigned int code, int value)
{
	ktime_t now;

	if (!((type == EV_ABS && (code == ABS_MT_TRACKING_ID || code == ABS_MT_POSITION_X)) ||
	      (type == EV_KEY && code == BTN_TOUCH && value == 1)))
		return;

	now = ktime_get();
	if (ktime_ms_delta(now, ib_info.last_touch_boost) < TOUCH_BOOST_COOLDOWN_MS)
		return;

	ib_info.last_touch_boost = now;
	gpexwa_interactive_boost_set(TOUCH_BOOST_DURATION_MS);
}

static int gpu_touch_boost_connect(struct input_handler *handler,
				   struct input_dev *dev,
				   const struct input_device_id *id)
{
	struct input_handle *handle;
	int ret;

	handle = kzalloc(sizeof(*handle), GFP_KERNEL);
	if (!handle)
		return -ENOMEM;

	handle->dev = dev;
	handle->handler = handler;
	handle->name = "gpu_touch_boost";

	ret = input_register_handle(handle);
	if (ret)
		goto err_free;

	ret = input_open_device(handle);
	if (ret)
		goto err_unreg;

	return 0;

err_unreg:
	input_unregister_handle(handle);
err_free:
	kfree(handle);
	return ret;
}

static void gpu_touch_boost_disconnect(struct input_handle *handle)
{
	input_close_device(handle);
	input_unregister_handle(handle);
	kfree(handle);
}

static const struct input_device_id gpu_touch_boost_ids[] = {
	{
		.flags = INPUT_DEVICE_ID_MATCH_EVBIT | INPUT_DEVICE_ID_MATCH_ABSBIT,
		.evbit = { BIT_MASK(EV_ABS) },
		.absbit = { [BIT_WORD(ABS_MT_POSITION_X)] = BIT_MASK(ABS_MT_POSITION_X) },
	},
	{
		.flags = INPUT_DEVICE_ID_MATCH_EVBIT | INPUT_DEVICE_ID_MATCH_KEYBIT,
		.evbit = { BIT_MASK(EV_KEY) },
		.keybit = { [BIT_WORD(BTN_TOUCH)] = BIT_MASK(BTN_TOUCH) },
	},
	{ },
};

static struct input_handler gpu_touch_boost_handler = {
	.event		= gpu_touch_boost_event,
	.connect	= gpu_touch_boost_connect,
	.disconnect	= gpu_touch_boost_disconnect,
	.name		= "gpu_touch_boost",
	.id_table	= gpu_touch_boost_ids,
};

int gpexwa_interactive_boost_init(void)
{
	int dt_clk;

	INIT_WORK(&ib_info.set_work, work_interactive_boost_set);
	INIT_DELAYED_WORK(&ib_info.unset_work, work_interactive_boost_unset);

	dt_clk = gpexbe_devicetree_get_int(interactive_info.highspeed_clock);
	ib_info.clock = (dt_clk > 0 && dt_clk < TOUCH_BOOST_FREQ_KHZ) ? dt_clk : TOUCH_BOOST_FREQ_KHZ;
	spin_lock_init(&ib_info.spinlock);

	if (!input_register_handler(&gpu_touch_boost_handler))
		ib_info.handler_registered = true;

	return 0;
}

void gpexwa_interactive_boost_term(void)
{
	if (ib_info.handler_registered) {
		input_unregister_handler(&gpu_touch_boost_handler);
		ib_info.handler_registered = false;
	}

	cancel_work_sync(&ib_info.set_work);
	cancel_delayed_work_sync(&ib_info.unset_work);

	gpex_clock_lock_clock(GPU_CLOCK_MIN_UNLOCK, INTERACTIVE_LOCK, 0);
}
