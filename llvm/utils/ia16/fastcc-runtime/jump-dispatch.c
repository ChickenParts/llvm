/* Keep the callees in a separate translation unit so this remains a code
   dispatch table, independently of constant-value lookup-table conversion. */
void jump_action0(void);
void jump_action1(void);
void jump_action2(void);
void jump_action3(void);
void jump_action4(void);
void jump_action5(void);
void jump_action6(void);
void jump_action7(void);

int jump_dispatch(int x) {
  switch (x) {
  case 0: jump_action0(); return 11;
  case 1: jump_action1(); return 22;
  case 2: jump_action2(); return 37;
  case 3: jump_action3(); return 41;
  case 4: jump_action4(); return 59;
  case 5: jump_action5(); return 63;
  case 6: jump_action6(); return 77;
  case 7: jump_action7(); return 81;
  default: return 0;
  }
}
