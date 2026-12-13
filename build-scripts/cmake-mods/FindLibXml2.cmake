if(NOT TARGET LibXml2::LibXml2)
  add_library(LibXml2::LibXml2 INTERFACE IMPORTED GLOBAL)
endif()
set(LibXml2_FOUND TRUE)
