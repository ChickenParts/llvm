/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Standard-vector checks for the original software DES routines. */
#include <des_crypt.h>
#include <stdio.h>
#include <string.h>

static int (*volatile ecb_crypt_call)(char *, char *, unsigned int, unsigned int) =
	ecb_crypt;
static int (*volatile cbc_crypt_call)(char *, char *, unsigned int,
	unsigned int, char *) = cbc_crypt;
static void (*volatile des_setparity_call)(char *) = des_setparity;
static int checks;
static int failures;

static void check(int condition, int code)
{
	++checks;
	if (!condition) {
		++failures;
		printf("LLVM-NEXTSTEP-LIBC-DES-SMOKE-FAIL %d\n", code);
	}
}

int main(void)
{
	static const unsigned char parity_expected[8] = {
		0x01, 0x01, 0x02, 0x02, 0x04, 0x04, 0x07, 0x07
	};
	static const unsigned char ecb_plain[8] = {
		0x01, 0x23, 0x45, 0x67, 0x89, 0xab, 0xcd, 0xef
	};
	static const unsigned char ecb_cipher[8] = {
		0x85, 0xe8, 0x13, 0x54, 0x0f, 0x0a, 0xb4, 0x05
	};
	static const unsigned char cbc_initial_iv[8] = {
		0x12, 0x34, 0x56, 0x78, 0x90, 0xab, 0xcd, 0xef
	};
	static const unsigned char cbc_plain[16] = {
		'N', 'o', 'w', ' ', 'i', 's', ' ', 't',
		'h', 'e', ' ', 't', 'i', 'm', 'e', ' '
	};
	static const unsigned char cbc_cipher[16] = {
		0xe5, 0xc7, 0xcd, 0xde, 0x87, 0x2b, 0xf2, 0x7c,
		0x43, 0xe9, 0x34, 0x00, 0x8c, 0x38, 0x9c, 0x0f
	};
	char parity_key[8] = {
		(char)0x80, (char)0x81, (char)0x82, (char)0x83,
		(char)0x84, (char)0x85, (char)0x86, (char)0x87
	};
	char key[8] = {
		0x13, 0x34, 0x57, 0x79, (char)0x9b, (char)0xbc,
		(char)0xdf, (char)0xf1
	};
	char cbc_key[8] = {
		0x01, 0x23, 0x45, 0x67, (char)0x89, (char)0xab,
		(char)0xcd, (char)0xef
	};
	char block[8];
	char cbc_data[16];
	char ivec[8];
	char before[8];
	int result;

	des_setparity_call(parity_key);
	check(memcmp(parity_key, parity_expected, sizeof(parity_expected)) == 0, 1);
	des_setparity_call(parity_key);
	check(memcmp(parity_key, parity_expected, sizeof(parity_expected)) == 0, 2);

	memcpy(block, ecb_plain, sizeof(block));
	result = ecb_crypt_call(key, block, sizeof(block), DES_SW | DES_ENCRYPT);
	check(result == DESERR_NONE, 3);
	check(memcmp(block, ecb_cipher, sizeof(block)) == 0, 4);
	result = ecb_crypt_call(key, block, sizeof(block), DES_SW | DES_DECRYPT);
	check(result == DESERR_NONE, 5);
	check(memcmp(block, ecb_plain, sizeof(block)) == 0, 6);

	memcpy(block, ecb_plain, sizeof(block));
	result = ecb_crypt_call(key, block, sizeof(block), DES_ENCRYPT);
	check(result == DESERR_NOHWDEVICE && !DES_FAILED(result), 7);
	check(memcmp(block, ecb_cipher, sizeof(block)) == 0, 8);

	memcpy(cbc_data, cbc_plain, sizeof(cbc_data));
	memcpy(ivec, cbc_initial_iv, sizeof(ivec));
	result = cbc_crypt_call(cbc_key, cbc_data, sizeof(cbc_data),
				DES_SW | DES_ENCRYPT, ivec);
	check(result == DESERR_NONE, 9);
	check(memcmp(cbc_data, cbc_cipher, sizeof(cbc_data)) == 0, 10);
	check(memcmp(ivec, cbc_cipher + 8, sizeof(ivec)) == 0, 11);

	memcpy(ivec, cbc_initial_iv, sizeof(ivec));
	result = cbc_crypt_call(cbc_key, cbc_data, sizeof(cbc_data),
				DES_SW | DES_DECRYPT, ivec);
	check(result == DESERR_NONE, 12);
	check(memcmp(cbc_data, cbc_plain, sizeof(cbc_data)) == 0, 13);
	check(memcmp(ivec, cbc_cipher + 8, sizeof(ivec)) == 0, 14);

	memcpy(before, block, sizeof(before));
	result = ecb_crypt_call(key, block, 7, DES_SW | DES_ENCRYPT);
	check(result == DESERR_BADPARAM && memcmp(block, before, sizeof(block)) == 0,
	      15);
	memcpy(ivec, cbc_initial_iv, sizeof(ivec));
	result = cbc_crypt_call(key, block, DES_MAXDATA + 1,
				DES_SW | DES_ENCRYPT, ivec);
	check(result == DESERR_BADPARAM && memcmp(block, before, sizeof(block)) == 0,
	      16);
	check(memcmp(ivec, cbc_initial_iv, sizeof(ivec)) == 0, 17);

	if (failures != 0)
		return 1;
	printf("LLVM-NEXTSTEP-LIBC-DES-SMOKE-PASS checks=%d\n", checks);
	return 0;
}
