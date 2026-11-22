int dense_values(int x) {
  switch (x) {
  case 0: return 11;
  case 1: return 22;
  case 2: return 37;
  case 3: return 41;
  case 4: return 59;
  case 5: return 63;
  case 6: return 77;
  case 7: return 81;
  default: return 0;
  }
}

void action(int);
void dense_calls(int x) {
  switch (x) {
  case 0: action(5); break;
  case 1: action(9); break;
  case 2: action(1); break;
  case 3: action(7); break;
  case 4: action(2); break;
  case 5: action(3); break;
  case 6: action(4); break;
  case 7: action(8); break;
  }
}
