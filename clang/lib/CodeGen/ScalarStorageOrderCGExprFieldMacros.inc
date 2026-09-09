#pragma push_macro("EmitLoadOfMatrixLValue")
#undef EmitLoadOfMatrixLValue
#define EmitLoadOfMatrixLValue                                               \
  _Pragma("pop_macro(\"EmitStoreOfScalar\")")                            \
  _Pragma("pop_macro(\"EmitLoadOfMatrixLValue\")")                       \
      EmitLoadOfMatrixLValue

// EmitLValueForField's unique MakeBitfield call marks the start of the narrow
// source range that needs typedef-aware field handling. In that range route
// both MakeAddrLValue calls through a distinct helper and hide the shared
// RecordDecl attribute from the two legacy overwrite blocks.
#pragma push_macro("MakeAddrLValue")
#undef MakeAddrLValue
#define MakeAddrLValue(...)                                                  \
  ::clang::CodeGen::scalar_storage_order_detail::                            \
      makeScalarStorageOrderAddrLValue(                                      \
          *this, base.getType(), field->getType(), __VA_ARGS__)
#pragma push_macro("MakeAddrLValue")
#undef MakeAddrLValue

#pragma push_macro("ScalarStorageOrderAttr")
#undef ScalarStorageOrderAttr
#define ScalarStorageOrderAttr                                               \
  ::clang::CodeGen::scalar_storage_order_detail::                            \
      SuppressedScalarStorageOrderAttr
#pragma push_macro("ScalarStorageOrderAttr")
#undef ScalarStorageOrderAttr

#pragma push_macro("MakeBitfield")
#undef MakeBitfield
#define MakeBitfield(Addr, Info, Type, BaseInfo, TBAAInfo)                   \
  _Pragma("pop_macro(\"MakeAddrLValue\")")                                \
  _Pragma("pop_macro(\"ScalarStorageOrderAttr\")")                       \
  _Pragma("pop_macro(\"MakeBitfield\")")                                 \
      MakeBitfield(                                                          \
          Addr,                                                              \
          ::clang::CodeGen::scalar_storage_order_detail::                    \
              adjustScalarStorageOrderBitFieldInfo(*this, base.getType(),    \
                                                    Info),                    \
          Type, BaseInfo, TBAAInfo) |                                        \
      ::clang::CodeGen::scalar_storage_order_detail::                        \
          scalarStorageOrderLValueTag(*this, base.getType(), Type)

#pragma push_macro("EmitLValueForFieldInitialization")
#undef EmitLValueForFieldInitialization
#define EmitLValueForFieldInitialization                                    \
  _Pragma("pop_macro(\"MakeAddrLValue\")")                                \
  _Pragma("pop_macro(\"ScalarStorageOrderAttr\")")                       \
  _Pragma("pop_macro(\"EmitLValueForFieldInitialization\")")             \
      EmitLValueForFieldInitialization
