NPB_VERSION = 3.4
NPB_SITE = $(BR2_EXTERNAL_RISCV_APPS_PATH)/npb/src/NPB3.4
NPB_SITE_METHOD = local

NPB_SRC = $(@D)/NPB3.4-OMP
NPB_BUILD=$(BR2_EXTERNAL_RISCV_APPS_PATH)/npb

# IS is written in C, all other benchmarks are written in Fortran.
# Each class produces a separate binary, with problem sizes determined
# at compile time by NPB_CLASSES
NPB_BENCHMARKS = bt cg ep ft is lu mg sp
NPB_CLASSES = S W A B

# Additional Class C builds that fit in the VP's 2 GiB of RAM:
# EP.C requires very little memory. IS.C requires approximately 1.1 GiB.
NPB_EXTRA = ep.C is.C


# Generate NPB's make.def configuration
# $(TARGET_CC) is a Buildroot variable containing the C command for the target architecture.
define NPB_MAKE_DEF
	printf '%s\n' \
		'FC = $(TARGET_FC)' \
		'FLINK = $$(FC)' \
		'FFLAGS = -O3 -fopenmp -fallow-invalid-boz -fallow-argument-mismatch' \
		'FLINKFLAGS = -O3 -fopenmp' \
		'F_LIB =' \
		'F_INC =' \
		'CC = $(TARGET_CC)' \
		'CLINK = $$(CC)' \
		'CFLAGS = -O3 -fopenmp' \
		'CLINKFLAGS = -O3 -fopenmp' \
		'C_LIB = -lm' \
		'C_INC =' \
		'UCC = $(HOSTCC)' \
		'BINDIR = ../bin' \
		'RAND = randi8' \
		'WTIME = wtime.c' \
		> $(NPB_SRC)/config/make.def
endef

# This builds the benchmarks for all the specified classes
# $(MAKE1) is a Buildroot-provided Make variable.
# PS: tr capitalizes the bench variables, because they are capitalized inside src
#     Also, whenever we are not referring to Make's variables and functions $$ must be used!
#     The % operator removes a suffix (e.g. bench=ep), while # remove the shortest matching prefix ending with a dot (e.g. class=C)
define NPB_BUILD_CMDS
	$(NPB_MAKE_DEF)

	mkdir -p $(NPB_SRC)/bin

	for bench in $(NPB_BENCHMARKS); do \
		for class in $(NPB_CLASSES); do \
			BENCH=$$(echo $$bench | tr a-z A-Z); \
			$(MAKE1) -C $(NPB_SRC)/$$BENCH clean && \
			$(MAKE1) -C $(NPB_SRC) $$bench CLASS=$$class SHELL=/bin/bash || exit 1; \
		done; \
	done

	for job in $(NPB_EXTRA); do \
		bench=$${job%.*}; \
		class=$${job#*.}; \
		BENCH=$$(echo $$bench | tr a-z A-Z); \
		$(MAKE1) -C $(NPB_SRC)/$$BENCH clean && \
		$(MAKE1) -C $(NPB_SRC) $$bench CLASS=$$class || exit 1; \
	done

	$(TARGET_CC) -O2 -o $(@D)/hclk $(NPB_PKGDIR)/hclk.c
endef

# $(TARGET_DIR) points to the directory containing the assembled target root filesystem.
define NPB_INSTALL_TARGET_CMDS
	# Install the benchmark binaries.
	for bin in $(NPB_SRC)/bin/*.x; do \
		$(INSTALL) -D -m 0755 $$bin $(TARGET_DIR)/usr/bin/npb/$$(basename $$bin) || exit 1; \
	done

	# Install the auxiliary clock utility.
	$(INSTALL) -D -m 0755 $(@D)/hclk $(TARGET_DIR)/usr/bin/hclk
endef

# $(NPB_PKGDIR) is a Buildroot Make variable containing the path to the npb directory
# -D: creates a missing dir in the destination path
# -m: sets the file permission
define NPB_INSTALL_INIT_SYSV
	$(INSTALL) -D -m 0755 $(NPB_PKGDIR)/S98npb $(TARGET_DIR)/etc/init.d/S98npb
	$(INSTALL) -D -m 0755 $(NPB_PKGDIR)/npb_run.sh $(TARGET_DIR)/usr/bin/npb_run.sh
endef


$(eval $(generic-package))