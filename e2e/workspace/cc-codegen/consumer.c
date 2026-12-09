extern unsigned zig_add(unsigned, unsigned);
extern __int128 wide_div(__int128, __int128);
extern unsigned char big_stack(unsigned char);

int main(void) {
    return zig_add(19, 23) != 42 || big_stack(41) != 42 ||
           wide_div(((__int128)1) << 90, 3) != (((__int128)1) << 90) / 3;
}
