set(LLVM_LINK_COMPONENTS Support)

add_llvm_tool(llvm-ia16-boot
  llvm-ia16-boot.cpp
  MBRLayout.cpp
  FATLayout.cpp
  )

install(FILES IA16Boot.cmake
  DESTINATION ${LLVM_INSTALL_PACKAGE_DIR}
  COMPONENT llvm-ia16-boot)
install(DIRECTORY examples/
  DESTINATION share/llvm/ia16-boot/examples
  COMPONENT llvm-ia16-boot)
