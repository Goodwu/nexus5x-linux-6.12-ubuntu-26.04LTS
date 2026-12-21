// SPDX-License-Identifier: GPL-2.0-only
/*
 * rtcstage - PID 1 helper between switch_root and /sbin/init.
 *
 * Trigger the Bullhead RTC hctosys restore synchronously from the final
 * global PID 1 context, before handing control to the real init. It never
 * reads the RTC, never sets the clock itself, and always hands off:
 *
 *   write("1") to /sys/class/rtc/rtc0/hctosys_try
 *     1        -> restore accepted; hand off
 *     -EAGAIN  -> backend not ready; retry only while the 5 s window remains
 *     other    -> terminal; hand off
 *   any opened-node attempt that does not return success
 *             -> one final write("0") attempts to close the boot latch
 *                so a later READY cannot re-grant this boot's one-shot
 *   A write() itself may block in VFS/sysfs or RTC I/O past the retry window;
 *   the deadline limits additional attempts, not the duration of one write.
 *   hand off by execv("/sbin/init"); on exec failure, print FATAL and wait
 *   forever (PID 1 must not exit).
 */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define RTC_TRY_PATH	"/sys/class/rtc/rtc0/hctosys_try"
#define TRY_TIMEOUT_MS	5000
#define RETRY_DELAY_MS	100

static int console_fd = -1;

static void stage_log(const char *msg)
{
	if (console_fd < 0)
		return;
	if (write(console_fd, msg, strlen(msg)) < 0) {
		/* Nothing else to do; the console is best-effort. */
	}
}

static long now_monotonic_ms(void)
{
	struct timespec ts;

	if (clock_gettime(CLOCK_MONOTONIC, &ts) < 0)
		return -1;
	return (long)ts.tv_sec * 1000L + ts.tv_nsec / 1000000L;
}

int main(void)
{
	char deadline_msg[96];
	long now, deadline;
	bool restore_accepted = false;
	int fd;

	/* switch_root chroots, but the cwd may still point into the old root. */
	if (chdir("/") != 0)
		stage_log("rtcstage: chdir / failed, continuing\n");

	console_fd = open("/dev/console", O_WRONLY);
	if (console_fd < 0)
		console_fd = open("/dev/tty0", O_WRONLY);
	/*
	 * Bound how long PID 1 keeps starting additional attempts. A single
	 * write() can still block in VFS/sysfs or RTC I/O beyond this deadline.
	 */
	fd = open(RTC_TRY_PATH, O_WRONLY);
	if (fd < 0) {
		stage_log("rtcstage: hctosys_try node open failed (missing node or old kernel); handing off to /sbin/init\n");
		goto handoff;
	}

	now = now_monotonic_ms();
	if (now < 0) {
		stage_log("rtcstage: cannot read monotonic clock; closing restore opportunity\n");
		goto close_latch;
	}
	deadline = now + TRY_TIMEOUT_MS;

	for (;;) {
		int rc;

		/* Re-check before every attempt; after expiry issue no more "1"s.
		 * The write already in flight can itself exceed the deadline.
		 */
		now = now_monotonic_ms();
		if (now < 0) {
			stage_log("rtcstage: monotonic clock read failed; closing restore opportunity\n");
			break;
		}
		if (now >= deadline)
			break;

		rc = write(fd, "1", 1);
		if (rc == 1) {
			restore_accepted = true;
			stage_log("rtcstage: hctosys try accepted\n");
			break;
		}
		if (rc < 0 && errno == EAGAIN) {
			struct timespec req = {
				.tv_sec = 0,
				.tv_nsec = RETRY_DELAY_MS * 1000000L,
			};
			struct timespec rem;

			while (nanosleep(&req, &rem) < 0 && errno == EINTR)
				req = rem;
			continue;
		}
		snprintf(deadline_msg, sizeof(deadline_msg),
			 "rtcstage: hctosys try terminal errno %d (%s); handing off\n",
			 errno, strerror(errno));
		stage_log(deadline_msg);
		break;
	}

close_latch:
	if (!restore_accepted) {
		int close_rc = write(fd, "0", 1);

		if (close_rc != 1) {
			snprintf(deadline_msg, sizeof(deadline_msg),
				 "rtcstage: close-write not delivered (ret %d, errno %d)\n",
				 close_rc, errno);
			stage_log(deadline_msg);
		}
	}

	close(fd);
	stage_log("rtcstage: handing off to /sbin/init\n");

handoff:
	if (console_fd >= 0) {
		close(console_fd);
		console_fd = -1;
	}
	{
		char *const argv[] = { "/sbin/init", NULL };
		execv("/sbin/init", argv);
	}
	{
		char fatal[96];
		int len = snprintf(fatal, sizeof(fatal),
				   "rtcstage: FATAL exec /sbin/init failed: %s\n",
				   strerror(errno));
		if (console_fd < 0)
			console_fd = open("/dev/console", O_WRONLY);
		if (console_fd >= 0 && len > 0)
			write(console_fd, fatal, (size_t)len);
	}
	for (;;)
		pause();
}
