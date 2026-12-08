/*
 * alarm_logic.s
 *
 *  Created on: Dec. 7, 2026
 *      Author: onyek
 */



@ ====================================================================
@  alarm_logic.s - Fridge Door Alarm, SEH500
@
@  GenAI declaration: generated with Claude (Anthropic) on 2026-12-06.
@  AI generated lines with Chat gpt 10 - 44
@  Reviewed, tested and changed by: Illia Ivashchenko
@ ====================================================================

        .syntax unified
        .cpu cortex-m4
        .thumb

@ AI generated code started
        .equ TICKS_PER_SECOND, 10     @ alarm_update runs every 100 ms
        .equ DEFAULT_LIMIT_S,  20     @ alarm limit after reset (s)
        .equ MIN_LIMIT_S,      5      @ smallest limit allowed (s)
        .equ MAX_LIMIT_S,      600    @ largest limit allowed (s)

        @ States returned by alarm_update (same numbers in main.c)
        .equ STATE_CLOSED,     0      @ door closed
        .equ STATE_OPEN_OK,    1      @ open, under half the limit
        .equ STATE_WARNING,    2      @ open, half the limit or more
        .equ STATE_ALARM,      3      @ open, limit reached
        .equ STATE_SILENCED,   4      @ alarm, buzzer stopped with SW2

        .equ GPIOB_PDOR,       0x400FF040  @ port B data output
        .equ GPIOC_PDOR,       0x400FF080  @ port C data output
        .equ GPIOE_PDOR,       0x400FF100  @ port E data output

        @ Values written to them. Each LED colour is ON when its pin is
        @ LOW (0). The buzzer is ON when its pin is HIGH (1).
        .equ LED_PINS_B,       0x00600000  @ PTB21 blue + PTB22 red
        .equ GREEN_PIN_E,      0x04000000  @ PTE26 green
        .equ BUZZER_PIN_C,     0x00000008  @ PTC3 buzzer
        .equ B_RED_ON,         0x00200000  @ port B: only blue HIGH, red on
        .equ B_BLUE_ON,        0x00400000  @ port B: only red HIGH, blue on

@       Variables in RAM. .bss is RAM that starts at 0,
@       .align 2 puts the variables on 4-byte boundaries, and .space 4
@       reserves 4 bytes for each one. Lab 4 made its variables with
@       .data and .word instead.
        .bss
        .align 2
limit_s:        .space 4    @ alarm limit in seconds
open_ticks:     .space 4    @ length of the current opening (ticks)
alarm_flag:     .space 4    @ 1 = the alarm went off this opening
silenced_flag:  .space 4    @ 1 = SW2 pressed during this alarm
alarm_count:    .space 4    @ how many times the alarm went off
open_count:     .space 4    @total number of times the door was opened
total_open_ticks:  .space 4   @total duration the door has been opened ,in ticks
longest_open_ticks:.space 4   @longest opening ,in ticks

        .text

@ AI generated code ended

@  STATE MACHINE

@ void alarm_init(void)
@ Sets the default limit and clears every counter. Call it once at
@ start-up, before alarm_update.

@ global and .type
        .global alarm_init
        .type   alarm_init, %function

@ push and pop are from Module 5 and Lab 5, and
@ saving lr before a bl is Module 5. Pushing r4 is not covered: it
@ only keeps the stack a multiple of 8 bytes, which ARM wants when
@ a function calls another function.
alarm_init:
        push    {r4, lr}            @ r4 only keeps the stack 8-byte aligned

        ldr     r0, =limit_s
        movs    r1, #DEFAULT_LIMIT_S
        str     r1, [r0]            @ limit_s = 20
        movs    r1, #0
        ldr     r0, =open_ticks
        str     r1, [r0]            @ the door is not open yet
        ldr     r0, =alarm_flag
        str     r1, [r0]
        ldr     r0, =silenced_flag
        str     r1, [r0]
        bl      alarm_reset_stats   @ clear the four statistics
        pop     {r4, pc}

@ uint32_t alarm_update(uint32_t door_open)
@ The alarm state machine. main.c calls it once every 100 ms tick.
@   in:  r0 = 1 if the door is open, 0 if it is closed
@   out: r0 = the new state (STATE_CLOSED ... STATE_SILENCED)
@ While the door is open it counts ticks and compares them with the
@ limit. When the door closes it saves the opening in the statistics.

        .global alarm_update
        .type   alarm_update, %function

@ push is from Module 5 and Lab 5. Why r4, r5 and
@ r6 is not covered: C expects r4-r11 to be unchanged after a
@ call, so the function saves the ones it uses here and gets them
@ back with pop at the end.
alarm_update:
        push    {r4, r5, r6, lr}

        ldr     r4, =open_ticks
        ldr     r5, [r4]            @ r5 = ticks the door has been open
        cmp     r0, #0
        bne     update_open         @ door open: keep counting

        @ ---- door closed ----
        cmp     r5, #0
        beq     update_closed       @ it was already closed
        mov     r0, r5              @ it has just closed:
        bl      record_opening      @ save this opening
        movs    r0, #0
        str     r0, [r4]            @ open_ticks = 0
        ldr     r1, =alarm_flag
        str     r0, [r1]            @ alarm_flag = 0
        ldr     r1, =silenced_flag
        str     r0, [r1]            @ silenced_flag = 0
update_closed:
        movs    r0, #STATE_CLOSED
        pop     {r4, r5, r6, pc}

        @ ---- door open ----
update_open:
        adds.w  r5, r5, #1          @ one more tick (100 ms)
        str     r5, [r4]
        ldr     r1, =limit_s
        ldr     r6, [r1]            @ r6 = limit in seconds
        movs    r1, #TICKS_PER_SECOND
        mul     r6, r6, r1          @ r6 = limit in ticks
        cmp     r5, r6

@ bhs = branch if higher or same, for numbers that
@ annot be negative. HS is in the condition table of Lab 3, but
@ no example used it.
        bhs     update_alarm        @ open time >= limit

@ lsr = shift right. Shifting right by 1 halves
@ the number. It is only in the shift table of Lab 3. Module 9
@ showed the opposite, lsl.

        lsr     r1, r6, #1          @ r1 = half the limit

        cmp     r5, r1
@ bhs = branch if higher or same, for numbers that
@ cannot be negative. HS is in the condition table of Lab 3, but
@ no example used it.
        bhs     update_warning      @ open time >= half: warning

        movs    r0, #STATE_OPEN_OK
        pop     {r4, r5, r6, pc}
update_warning:
        movs    r0, #STATE_WARNING
        pop     {r4, r5, r6, pc}

update_alarm:
        ldr     r1, =alarm_flag     @ count each alarm only once
        ldr     r2, [r1]
        cmp     r2, #0
        bne     update_counted
        movs    r2, #1
        str     r2, [r1]            @ alarm_flag = 1
        ldr     r1, =alarm_count
        ldr     r2, [r1]
        adds.w  r2, r2, #1
        str     r2, [r1]            @ alarm_count = alarm_count + 1
update_counted:
        ldr     r1, =silenced_flag
        ldr     r2, [r1]
        cmp     r2, #0
        bne     update_silenced     @ SW2 was pressed: stay quiet
        movs    r0, #STATE_ALARM
        pop     {r4, r5, r6, pc}
update_silenced:
        movs    r0, #STATE_SILENCED
        pop     {r4, r5, r6, pc}

@ uint32_t alarm_silence(void)
@ Called when SW2 is pressed. Stops the buzzer until the door closes.
@   out: r0 = 1 if an alarm was just silenced,
@             0 if there was no alarm or it was already silenced

        .global alarm_silence
        .type   alarm_silence, %function
alarm_silence:
        ldr     r1, =alarm_flag
        ldr     r0, [r1]
        cmp     r0, #0
        beq     silence_done        @ no alarm: return 0
        ldr     r1, =silenced_flag
        ldr     r2, [r1]
        cmp     r2, #0
        bne     silence_already     @ already silenced: return 0
        movs    r0, #1
        str     r0, [r1]            @ silenced_flag = 1, return 1
silence_done:
        bx      lr
silence_already:
        movs    r0, #0
        bx      lr


@ uint32_t alarm_set_limit(uint32_t seconds)
@ Saves a new alarm limit if it is from 5 to 600 seconds.
@   in:  r0 = the new limit in seconds
@   out: r0 = 1 if saved, 0 if out of range (old limit kept)


        .global alarm_set_limit
        .type   alarm_set_limit, %function
alarm_set_limit:
        cmp     r0, #MIN_LIMIT_S

@ blo = branch if lower, for numbers that cannot
@ be negative. LO is in the condition table of Lab 3, but no
@ example used it.

        blo     limit_rejected      @ too small

        ldr     r1, =MAX_LIMIT_S
        cmp     r0, r1
@ bhi = branch if higher, for numbers that cannot
@ be negative. HI is in the condition table of Lab 3, but no
@ example used it.

        bhi     limit_rejected      @ too big

        ldr     r1, =limit_s
        str     r0, [r1]            @ limit_s = seconds
        movs    r0, #1
        bx      lr
limit_rejected:
        movs    r0, #0
        bx      lr

@ uint32_t alarm_get_open_seconds(void)
@ Returns how long the door has been open, in whole seconds
@ (0 while it is closed).

        .global alarm_get_open_seconds
        .type   alarm_get_open_seconds, %function
alarm_get_open_seconds:
        ldr     r1, =open_ticks
        ldr     r0, [r1]
        movs    r1, #TICKS_PER_SECOND
@ udiv = unsigned divide. It is only in the
@ arithmetic table of Lab 3. Module 9 showed sdiv, which gives the
@ same result for numbers that cannot be negative.
        udiv    r0, r0, r1          @ ticks / 10 = seconds

        bx      lr

@  LED AND BUZZER

@ void alarm_show(uint32_t state, uint32_t tick)
@ Shows a state from alarm_update on the RGB LED and the buzzer.
@   in: r0 = state, r1 = tick (counts 100 ms steps, for the patterns)
@ r4, r5 and r6 hold the values for ports B, E and C. They start as
@ everything off, each state changes only what it needs, and the end
@ writes the three values to the data output registers (PDOR).

        .global alarm_show
        .type   alarm_show, %function

@  C expects r4-r11 to be unchanged after a
@  call, so the function saves the ones it uses here and gets them
@  back with pop at the end.
alarm_show:
        push    {r4, r5, r6, lr}

@ each LED colour is ON when its pin is LOW (0) and OFF when
@ it is HIGH (1). Module 8 assumed HIGH = on.
        ldr     r4, =LED_PINS_B     @ port B: red and blue off (HIGH)
        ldr     r5, =GREEN_PIN_E    @ port E: green off (HIGH)

        movs    r6, #0              @ port C: buzzer off (LOW)

        cmp     r0, #STATE_OPEN_OK
        beq     show_green
        cmp     r0, #STATE_WARNING
        beq     show_yellow
        cmp     r0, #STATE_ALARM
        beq     show_alarm
        cmp     r0, #STATE_SILENCED
        beq     show_silenced

        @ ---- door closed: blue flashes for one tick every 1.6 s ----
        ands.w  r3, r1, #15         @ low 4 bits of tick: 0-15, repeating
        cmp     r3, #0
        bne     show_write          @ not 0: everything stays off

@ each LED colour is ON when its pin is LOW (0) and OFF when
@ it is HIGH (1). Module 8 assumed HIGH = on.
        ldr     r4, =B_BLUE_ON

        b       show_write


@ each LED colour is ON when its pin is LOW (0) and OFF when
@ it is HIGH (1). Module 8 assumed HIGH = on.
show_green:                         @ ---- open: green ----
        movs    r5, #0

        b       show_write


@ each LED colour is ON when its pin is LOW (0) and OFF when
@ it is HIGH (1). Module 8 assumed HIGH = on.

show_yellow:                        @ ---- warning: red + green = yellow ----
        ldr     r4, =B_RED_ON
        movs    r5, #0

        b       show_write

@ Each LED colour is ON when its pin is LOW (0) and OFF when
@ it is HIGH (1). Module 8 assumed HIGH = on.
show_alarm:                         @ ---- alarm: red, beep 200 ms on/off
        ldr     r4, =B_RED_ON

        ands.w  r3, r1, #2          @ bit 1 of tick flips every 200 ms
        cmp     r3, #0
        bne     show_write          @ the quiet 200 ms
        movs    r6, #BUZZER_PIN_C
        b       show_write

show_silenced:                      @ ---- silenced: red blinks, no sound
        ands.w  r3, r1, #8          @ bit 3 of tick flips every 800 ms
        cmp     r3, #0
        bne     show_write          @ the dark 800 ms

@ each LED colour is ON when its pin is LOW (0) and OFF when
@ it is HIGH (1). Module 8 assumed HIGH = on.
        ldr     r4, =B_RED_ON



show_write:
        ldr     r0, =GPIOB_PDOR
        str     r4, [r0]            @ red and blue
        ldr     r0, =GPIOE_PDOR
        str     r5, [r0]            @ green
        ldr     r0, =GPIOC_PDOR
        str     r6, [r0]            @ buzzer
        pop     {r4, r5, r6, pc}


//Gabriella's part
@ DOOR OPENING STATISTICS
@ void alarm_reset_stats(void)
@ Clears all statistics:
@ alarm count, opening count, total open time and longest open time.

        .global alarm_reset_stats
        .type   alarm_reset_stats, %function

alarm_reset_stats:
        movs    r1, #0

        ldr     r0, =alarm_count
        str     r1, [r0]

        ldr     r0, =open_count
        str     r1, [r0]

        ldr     r0, =total_open_ticks
        str     r1, [r0]

        ldr     r0, =longest_open_ticks
        str     r1, [r0]

        bx      lr


@ void record_opening(uint32_t duration_ticks)
@ Records one completed door opening.
@ Input: r0 = duration of the opening in 100 ms ticks.

        .global record_opening
        .type   record_opening, %function

record_opening:
        @ Increment the number of completed openings
        ldr     r1, =open_count
        ldr     r2, [r1]
        adds.w  r2, r2, #1
        str     r2, [r1]

        @ Add this opening to the total open time
        ldr     r1, =total_open_ticks
        ldr     r2, [r1]
        adds    r2, r2, r0
        str     r2, [r1]

        @ Update the longest opening if this one is longer
        ldr     r1, =longest_open_ticks
        ldr     r2, [r1]
        cmp     r0, r2
        bls     record_done

        str     r0, [r1]

record_done:
        bx      lr


@ uint32_t alarm_get_open_count(void)
@ Returns the number of completed door openings.

        .global alarm_get_open_count
        .type   alarm_get_open_count, %function

alarm_get_open_count:
        ldr     r1, =open_count
        ldr     r0, [r1]
        bx      lr


@ uint32_t alarm_get_total_open_seconds(void)
@ Returns total completed door-open time in whole seconds.

        .global alarm_get_total_open_seconds
        .type   alarm_get_total_open_seconds, %function

alarm_get_total_open_seconds:
        ldr     r1, =total_open_ticks
        ldr     r0, [r1]
        movs    r1, #TICKS_PER_SECOND
        udiv    r0, r0, r1
        bx      lr


@ uint32_t alarm_get_longest_open_seconds(void)
@ Returns the longest completed opening in whole seconds.

        .global alarm_get_longest_open_seconds
        .type   alarm_get_longest_open_seconds, %function

alarm_get_longest_open_seconds:
        ldr     r1, =longest_open_ticks
        ldr     r0, [r1]
        movs    r1, #TICKS_PER_SECOND
        udiv    r0, r0, r1
        bx      lr


@ uint32_t alarm_get_average_open_seconds(void)
@ Returns the average completed opening duration in whole seconds.
@ Returns 0 if there have been no completed openings.

        .global alarm_get_average_open_seconds
        .type   alarm_get_average_open_seconds, %function

alarm_get_average_open_seconds:
        ldr     r1, =open_count
        ldr     r2, [r1]
        cmp     r2, #0
        beq     average_is_zero

        ldr     r1, =total_open_ticks
        ldr     r0, [r1]

        @ Average ticks = total ticks / number of openings
        udiv    r0, r0, r2

        @ Convert average ticks to seconds
        movs    r1, #TICKS_PER_SECOND
        udiv    r0, r0, r1
        bx      lr

average_is_zero:
        movs    r0, #0
        bx      lr

@ uint32_t alarm_get_alarm_count(void)
@ Returns the number of times the alarm has activated.

        .global alarm_get_alarm_count
        .type   alarm_get_alarm_count, %function

alarm_get_alarm_count:
        ldr     r1, =alarm_count
        ldr     r0, [r1]
        bx      lr
