# Pavel Novák
# Completed on 11/11/1024
# github.com/Pavel-N

.data
.align  2
# (0x0000-0000)
stuff:
.word 0
# Array length (0x0000-0004)
len:
.word 5
# Array start address (0x0000-0008)
# By reading value at address 0x0000-0008, youll get address of where lies the first item of the array - 0x0000-0008 is not the adress where the array begins!!
array_start:
.word 0x0000000C
# Array values (0x0000-000C)
array:
#.word 1,2,3,4,5
.word 0x3F800000,0x40000000,0x40400000,0x40800000,0x40A00000


.text
jal start

# floor_log_funct(float a0) -> float a1
floor_log_func:
	floor_log a1, a0     # a1 = floor(log_2(a0))
    jalr ra            # return - jump to return address

start:
	lw s1, 0x00000004(zero)   # s1 = length, length can be found in memory at 0x0000-0004
	add s2, zero, zero        # initialize s2 = i = 0
	
	lw s10, 0x00000008(zero)  # set s10 to the address in the memory (0x0000-0008), data at this address tells us where the array starts
	for:
		lw a0, (s10)            # set input parameter to number from array
		jal floor_log_func      # perform floor_log for a0
		sw a1, (s10)            # write output a1 to array
	
		addi s10, s10, 4        # move to next address in array (next number)
		addi s2, s2, 1          # i++
		beq s2, s1, end         # end if i == length
		jal for                 # else continue

end:
