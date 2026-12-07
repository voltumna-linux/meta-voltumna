# Move openvino-telemetry into its own subpackage

PACKAGES:prepend = "${@bb.utils.contains('PACKAGECONFIG', 'python3', '${PN}-python3-telemetry', '', d)} "
FILES:${PN}-python3-telemetry = "${PYTHON_SITEPACKAGES_DIR}/openvino_telemetry* ${bindir}/opt_in_out"
RDEPENDS:${PN}-python3-telemetry += "python3-core ${PN}-python3"
