extern "C" int lto_a(int);
extern "C" int lto_b(int);
extern "C" int puts(const char *);

int main() {
  if (lto_a(11) + lto_b(7) != 172)
    return 1;
  puts("DOS32 THINLTO PASS");
  return 37;
}
