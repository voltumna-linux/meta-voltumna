# SPDX-FileCopyrightText: Copyright (C) 2026 Bruce Ashfield
#
# SPDX-License-Identifier: MIT
#
# BBMASK for the ptest images in the vruntime and vcontainer multiconfigs.
#
# None of these multiconfigs build ptest images, but each of them parses
# one variant per ptest recipe, and every variant is checked again on each
# bitbake run.
#
# Matches the recipe and any bbappend for it, in every layer, e.g.
#   meta/recipes-core/images/core-image-ptest.bb
#   meta-python/recipes-core/images/meta-python-image-ptest-fast.bb
BBMASK += "/[^/]*-image-ptest[^/]*\.bb"
