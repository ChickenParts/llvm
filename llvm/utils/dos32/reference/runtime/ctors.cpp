// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

extern "C" {
extern int dos32_runtime_parent_run;
extern int dos32_runtime_child_run;
extern int dos32_runtime_atexit_seen;
void dos32_runtime_serial(const char *Text);
void dos32_runtime_fail(const char *Text);
}

static int ConstructorOrder;
static int DestructorOrder;

class RuntimeProbe {
  int Id;

public:
  explicit RuntimeProbe(int Value) : Id(Value) {
    ConstructorOrder = ConstructorOrder * 10 + Id;
  }

  ~RuntimeProbe() {
    DestructorOrder = DestructorOrder * 10 + Id;
    if (Id == 2) {
      if (ConstructorOrder != 12 || DestructorOrder != 2) {
        dos32_runtime_fail("global destructor entry order");
        return;
      }
      if (dos32_runtime_child_run)
        dos32_runtime_serial("DOS32REF_CHILD_DTOR_2\r\n");
      else if (dos32_runtime_parent_run)
        dos32_runtime_serial("DOS32REF_PARENT_DTOR_2\r\n");
      return;
    }

    if (dos32_runtime_child_run) {
      if (ConstructorOrder != 12 || DestructorOrder != 21) {
        dos32_runtime_fail("child global destructor order");
        return;
      }
      dos32_runtime_serial("DOS32REF_CHILD_DTOR\r\n");
      return;
    }

    if (!dos32_runtime_parent_run)
      return;
    if (ConstructorOrder != 12 || DestructorOrder != 21 ||
        !dos32_runtime_atexit_seen) {
      dos32_runtime_fail("parent atexit or global destructor order");
      return;
    }
    dos32_runtime_serial("DOS32REF_PARENT_DTOR_1\r\n");
    dos32_runtime_serial("DOS32REF_DONE\r\n");
  }
};

static RuntimeProbe First(1);
static RuntimeProbe Second(2);

extern "C" int dos32_runtime_constructors_ok() {
  return ConstructorOrder == 12;
}
