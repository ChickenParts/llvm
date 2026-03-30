// DOS hello world using INT 21h AH=09h (print $-terminated string)
void main(void) {
    static const char msg[] = "Hello, DOS!\r\n$";
    // INT 21h AH=09h: print string at DS:DX
    __asm__ volatile(
        "movw %0, %%dx\n\t"
        "movb $0x09, %%ah\n\t"
        "int $0x21"
        :
        : "r"(msg)
        : "ax", "dx"
    );
}
