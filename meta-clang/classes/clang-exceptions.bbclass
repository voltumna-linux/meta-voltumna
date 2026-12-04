# In the new layer format conf/layer.conf can only set variables allowed by
# LAYER_PASSTHROUGH_VARS_PREFIXES and override-conditional operations
# (:append:x, :remove:x) are not evaluated there. conf/nonclangable.conf and
# conf/nonscanable.conf use both, so pull them in through a class instead:
# classes are parsed with the full recipe overrides active.

require conf/nonclangable.conf
require conf/nonscanable.conf