/* Authored fixture; original string providers remain unchanged. */
extern char *strcat(char *, const char *);
extern char *strncat(char *, const char *, unsigned long);
extern char *strchr(const char *, int), *strrchr(const char *, int);
extern char *strtok(char *, const char *);
extern int write(int, const void *, int);

static int equal(const char *a, const char *b) {
  if (!a || !b) return a == b;
  while (*a && *a == *b) { ++a; ++b; }
  return *a == *b;
}

int main(int argc, char **argv) {
  static const unsigned int prefixes[] = {0, 1, 3, 4, 7, 8, 15};
  static const unsigned int lengths[] = {0, 1, 3, 4, 7, 8, 15, 16, 31};
  static const unsigned int limits[] = {0, 1, 2, 3, 7, 15, 16, 32};
  unsigned char source[96], destination[96], search[513];
  unsigned int p, l, n, sa, da, i, a, b, copied, first, last, c;
  char tokens[] = ",,alpha:beta,,gamma::";
  char reset[] = "new";
  char empty[] = "";
  char delims[] = ":::";
  char all[] = "whole,string";
  static const char pass[] = "NEXT-DEFAULTS-STRINGS-PASS\n";
  if (argc > 1 && argv[1][0] == 'w') {
    static const char widepass[] = "NEXT-STRCHR-WIDE-PASS\n";
    static const char widefail[] = "NEXT-STRCHR-WIDE-FAIL\n";
    const char *s = "abc";
    int correct = strchr(s, 256) == s + 3 && strchr(s, -256) == s + 3;
    for (i = 0; i < 255; ++i) search[i] = (unsigned char)(i + 1);
    search[255] = 0;
    for (c = 0; c < 256; ++c) {
      char *expected = (char *)search + (c ? c - 1 : 255);
      if (strchr((char *)search, (int)c + 256) != expected ||
          strchr((char *)search, (int)c - 256) != expected ||
          strchr((char *)search, (int)c + 0x123400) != expected)
        correct = 0;
    }
    if (strchr((char *)search, -2147483647 - 1) != (char *)search + 255 ||
        strchr((char *)search, 2147483647) != (char *)search + 254)
      correct = 0;
    if (correct) return write(1, widepass, sizeof(widepass) - 1) < 0 ? 33 : 0;
    write(1, widefail, sizeof(widefail) - 1);
    return 32;
  }
  for (p = 0; p < sizeof(prefixes) / sizeof(prefixes[0]); ++p)
    for (l = 0; l < sizeof(lengths) / sizeof(lengths[0]); ++l)
      for (sa = 0; sa < 4; ++sa)
        for (da = 0; da < 4; ++da) {
          a = 4 + sa; b = 4 + da;
          for (n = 0; n <= sizeof(limits) / sizeof(limits[0]); ++n) {
            for (i = 0; i < sizeof(source); ++i) source[i] = 0xa4;
            for (i = 0; i < lengths[l]; ++i)
              source[a + i] = (unsigned char)((i * 37 + 11) % 255 + 1);
            source[a + lengths[l]] = 0;
            for (i = 0; i < sizeof(destination); ++i) destination[i] = 0xa5;
            for (i = 0; i < prefixes[p]; ++i)
              destination[b + i] = (unsigned char)('a' + i % 26);
            destination[b + prefixes[p]] = 0;
            copied = lengths[l];
            if (n == sizeof(limits) / sizeof(limits[0])) {
              if (strcat((char *)destination + b, (char *)source + a) !=
                  (char *)destination + b) return 1;
            } else {
              if (copied > limits[n]) copied = limits[n];
              if (strncat((char *)destination + b, (char *)source + a, limits[n]) !=
                  (char *)destination + b) return 2;
            }
            for (i = 0; i < sizeof(destination); ++i) {
              unsigned char expected = 0xa5;
              if (i >= b && i < b + prefixes[p])
                expected = (unsigned char)('a' + (i - b) % 26);
              else if (i >= b + prefixes[p] && i < b + prefixes[p] + copied)
                expected = source[a + i - b - prefixes[p]];
              else if (i == b + prefixes[p] + copied) expected = 0;
              if (destination[i] != expected) return 3;
            }
            for (i = 0; i < sizeof(source); ++i) {
              unsigned char expected = 0xa4;
              if (i >= a && i < a + lengths[l])
                expected = (unsigned char)(((i - a) * 37 + 11) % 255 + 1);
              else if (i == a + lengths[l]) expected = 0;
              if (source[i] != expected) return 4;
            }
          }
        }
  for (i = 0; i < 512; ++i) search[i] = (unsigned char)(i % 255 + 1);
  search[512] = 0;
  for (c = 0; c < 256; ++c) {
    first = 513; last = 513;
    for (i = 0; i <= 512; ++i)
      if (search[i] == c) { if (first == 513) first = i; last = i; }
    if (strchr((char *)search, c) != (char *)search + first) return 5;
    if (strrchr((char *)search, c) != (char *)search + last) return 6;
  }
  if (strchr("abcabc", 'Z') || strrchr("abcabc", 'Z')) return 7;
  if (!equal(strtok(tokens, ",:"), "alpha") ||
      !equal(strtok(0, ",:"), "beta") ||
      !equal(strtok(0, ",:"), "gamma") || strtok(0, ",:") ||
      strtok(0, ",:")) return 8;
  if (!equal(strtok(reset, ","), "new") || strtok(0, ",")) return 9;
  if (strtok(empty, ",") || strtok(delims, ":")) return 10;
  if (!equal(strtok(all, ""), "whole,string") || strtok(0, "")) return 11;
  return write(1, pass, sizeof(pass) - 1) == sizeof(pass) - 1 ? 0 : 12;
}
