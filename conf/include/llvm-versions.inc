# Toolchain versions and pinned sources shared by the recipes in this layer
# and by the bbappends it ships for recipes of other layers.
LLVM22VERSION = "22.1.8"
LLVM20VERSION = "20.1.8"
LLVM17VERSION = "17.0.6"
LLVM16VERSION = "16.0.6"
LLVM15VERSION = "15.0.7"
LLVM14VERSION = "14.0.6"

# vulkan-sdk-1.4.341.0
SPIRV_HEADERS_SRCREV = "04f10f650d514df88b76d25e83db360142c7b174"
SPIRV_TOOLS_SRCREV = "fbe4f3ad913c44fe8700545f8ffe35d1382b7093"

# intel-graphics-compiler 2.43.x: revisions listed in its release notes
# (the vulkan-sdk pins above lack SPV_INTEL predicated IO capabilities)
IGC_SPIRV_HEADERS_SRCREV = "575b6512579ebde466ed3dfc04e413439d14d95d"
IGC_SPIRV_TOOLS_SRCREV = "f80351511e9c4672e284842c7b124315c511078a"
