// RUN: %clang_cc1 -std=gnu11 -fgnu-conditional-lvalues -O0 -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -std=gnu11 -fgnu-conditional-lvalues -O2 -emit-llvm -o - %s | FileCheck %s

struct OneBit {
  unsigned long before : 3;
  unsigned long selected : 1;
  unsigned long after : 3;
};

struct TwoBits {
  unsigned long before : 3;
  unsigned long selected : 2;
  unsigned long after : 3;
};

static int EventLog[8];
static int EventCount;
static int RHSCalls;
static int ConditionCalls;
static int OneBaseCalls;
static int TwoBaseCalls;
static int Choice;
static volatile unsigned long RHSVariable;

static void record_event(int Event) { EventLog[EventCount++] = Event; }

__attribute__((noinline)) static unsigned long rhs_value(void) {
  ++RHSCalls;
  record_event(1);
  return 3;
}

__attribute__((noinline)) static int condition_value(void) {
  ++ConditionCalls;
  RHSVariable = 3;
  record_event(2);
  return Choice;
}

__attribute__((noinline)) static struct OneBit *one_base(struct OneBit *P) {
  ++OneBaseCalls;
  record_event(3);
  return P;
}

__attribute__((noinline)) static struct TwoBits *two_base(struct TwoBits *P) {
  ++TwoBaseCalls;
  record_event(4);
  return P;
}

void assign_selected(struct OneBit *One, struct TwoBits *Two) {
  (condition_value() ? one_base(One)->selected : two_base(Two)->selected) =
      rhs_value();
}

void assign_volatile_rhs(struct OneBit *One, struct TwoBits *Two) {
  (condition_value() ? one_base(One)->selected : two_base(Two)->selected) =
      RHSVariable;
}

static void reset_counts(int SelectOne) {
  EventCount = RHSCalls = ConditionCalls = OneBaseCalls = TwoBaseCalls = 0;
  Choice = SelectOne;
}

static int run_one(void) {
  struct OneBit One = {5, 0, 6};
  struct TwoBits Two = {4, 1, 3};
  reset_counts(1);
  assign_selected(&One, &Two);
  return EventCount == 3 && EventLog[0] == 1 && EventLog[1] == 2 &&
         EventLog[2] == 3 && RHSCalls == 1 && ConditionCalls == 1 &&
         OneBaseCalls == 1 && TwoBaseCalls == 0 && One.selected == 1 &&
         One.before == 5 && One.after == 6 && Two.selected == 1 &&
         Two.before == 4 && Two.after == 3;
}

static int run_two(void) {
  struct OneBit One = {2, 0, 7};
  struct TwoBits Two = {6, 0, 1};
  reset_counts(0);
  assign_selected(&One, &Two);
  return EventCount == 3 && EventLog[0] == 1 && EventLog[1] == 2 &&
         EventLog[2] == 4 && RHSCalls == 1 && ConditionCalls == 1 &&
         OneBaseCalls == 0 && TwoBaseCalls == 1 && One.selected == 0 &&
         One.before == 2 && One.after == 7 && Two.selected == 3 &&
         Two.before == 6 && Two.after == 1;
}

static int run_volatile_rhs(void) {
  struct OneBit One = {2, 0, 7};
  struct TwoBits Two = {6, 0, 1};
  RHSVariable = 1;
  reset_counts(0);
  assign_volatile_rhs(&One, &Two);
  return ConditionCalls == 1 && OneBaseCalls == 0 && TwoBaseCalls == 1 &&
         One.selected == 0 && Two.selected == 1;
}

int main(void) {
  return run_one() && run_two() && run_volatile_rhs() ? 0 : 1;
}

// CHECK-LABEL: define{{.*}} void @assign_selected(
// CHECK: call{{.*}} @rhs_value()
// CHECK: call{{.*}} @condition_value()
// CHECK: call{{.*}} @one_base(
// CHECK: call{{.*}} @two_base(
// CHECK-LABEL: define{{.*}} void @assign_volatile_rhs(
// CHECK: load volatile i{{[0-9]+}}
// CHECK: call{{.*}} @condition_value()
