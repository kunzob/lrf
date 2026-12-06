#include	"main.h"

unsigned char is_lower(unsigned char c)
{
	if (c >= 'a' && c <= 'z')	return(1);
	else						return(0);
}

alt_u16 str2hex(unsigned char *s)
{
	alt_u16 hex;

	hex = 0;
	while(*s)
	{
		if (*s >= '0' && *s <= '9')	hex = hex * 16 + *s - '0';
		else						hex = hex * 16 + *s - 'A' + 10;
		s++;
	}
	return(hex);
}

alt_u32 str32hex(alt_u8 *s)
{
	alt_u32 hex;

	hex = 0;
	while(*s){
		if (*s >= '0' && *s <= '9')	hex = hex*16 + *s - '0';
		else						hex = hex*16 + *s - 'A' + 10;
		s++;
	}
	return(hex);
}

char str_cmp(unsigned char *s1, unsigned char *s2)
{
	while (*s1 == *s2 && (*s1) && (*s2)){
		s1++;
		s2++;
	}
	return(*s1 - *s2);
}

void str_cpy(char *dest, const char *src)
{
	char *tmp = (char *)dest, *s = (char *)src;

	while (*s != '\0') *tmp++ = *s++;
	*tmp = '\0';
}

unsigned char to_upper(unsigned char c)
{
	c &= 0xdf;
	return(c);
}



