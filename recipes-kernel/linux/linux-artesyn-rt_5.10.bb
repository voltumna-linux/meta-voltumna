require recipes-kernel/linux/linux-artesyn_5.10.bb

SRC_URI:append = " \
	file://preempt_rt.cfg \
	file://patch-5.10.276-rt172.patch \
	"
