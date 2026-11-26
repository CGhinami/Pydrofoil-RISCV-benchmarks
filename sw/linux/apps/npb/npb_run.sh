#!/bin/sh

JOB=/etc/npb_job

[ -f "$JOB" ] || exit 0
. "$JOB"

export OMP_NUM_THREADS="${OMP_NUM_THREADS:-1}"

BIN=/usr/bin/npb/${NPB_BENCH}.x

# Initialize simdev and discover base address once
simdev_init() {
    SIMDEV_BASE=$(hclk init) || return 1
    echo "SIMDEV_BASE=$SIMDEV_BASE"
}

# Read simulation host clock
hclk_read() {
    hclk read "$SIMDEV_BASE"
}

# Stop simulation
simdev_stop() {
    devmem "$SIMDEV_BASE" 32 1
}

if [ ! -x "$BIN" ]; then
    echo "NPB: $BIN not found"
    simdev_init || exit 1
    echo "Stopping simulation..."
    simdev_stop
    exit 127
fi

# Initialize
simdev_init || exit 1

echo "NPB: running $NPB_BENCH with OMP_NUM_THREADS=$OMP_NUM_THREADS"

# Run benchmarks
for i in $(seq 1 10);
do
    start=$(hclk_read) || exit 1
    echo "NPB_HCLK_START=$start"

    "$BIN"
    bin_status=$?

    end=$(hclk_read) || exit 1
    echo "NPB_HCLK_END=$end"

    echo "NPB_EXIT=$bin_status"
done

# Stop simulation
echo "Stopping simulation..."
simdev_stop