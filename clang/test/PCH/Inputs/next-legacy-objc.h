__attribute__((objc_root_class))
@interface LegacyRoot { int value; }
+ (LegacyRoot *)make:(LegacyRoot *)object;
@end
