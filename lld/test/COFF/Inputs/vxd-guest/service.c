// The ordinary C references exercise internal OFF32 and cross-object REL32.
typedef unsigned int u32;

struct response {
  u32 value, data, bss, control, invocation;
};

struct ioctl {
  u32 client, vm, internal, code, input, input_size;
  struct response *output;
  u32 output_size, *bytes_returned;
};

extern void vxd_control(void);
volatile u32 initialized = 0x13579bdf;
volatile u32 *volatile relocated_data = &initialized;
volatile u32 invocation_count;
volatile u32 initialization_result;

int vxd_request(struct ioctl *request);

#ifdef LE_GUEST_TRACE
extern void vxd_putc(unsigned char);

static void trace_hex(u32 value) {
  static const char digits[] = "0123456789abcdef";
  for (int shift = 28; shift >= 0; shift -= 4)
    vxd_putc(digits[(value >> shift) & 15]);
  vxd_putc(' ');
}

static int trace_service(void) {
  struct response result;
  u32 bytes = 0;
  struct ioctl request;
  request.code = 1;
  request.output = &result;
  request.output_size = sizeof(result);
  request.bytes_returned = &bytes;
  if (vxd_request(&request) || bytes != sizeof(result))
    return 1;
  static const char prefix[] = "\nLLD-VXD ";
  for (const char *p = prefix; *p; ++p)
    vxd_putc(*p);
  trace_hex(result.value);
  trace_hex(result.data);
  trace_hex(result.bss);
  trace_hex(result.control);
  trace_hex(result.invocation);
  vxd_putc('\n');
  invocation_count = 0;
  return result.value != 0x37c048bf || result.invocation != 1;
}
#endif

int vxd_initialize(void) {
  if (invocation_count || *relocated_data != 0x13579bdf)
    return 1;
  initialization_result = 0x2468ace0;
#ifdef LE_GUEST_TRACE
  return trace_service();
#else
  return 0;
#endif
}

int vxd_request(struct ioctl *request) {
  if (request->code == 0 || request->code == ~0U)
    return 0;
  if (request->code != 1 || request->output_size < sizeof(struct response) ||
      !request->output || !request->bytes_returned)
    return 87; // ERROR_INVALID_PARAMETER
  request->output->value = *relocated_data + initialization_result;
  request->output->data = (u32)relocated_data;
  request->output->bss = (u32)&invocation_count;
  request->output->control = (u32)&vxd_control;
  request->output->invocation = ++invocation_count;
  *request->bytes_returned = sizeof(struct response);
  return 0;
}
