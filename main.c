/*
 * Copyright 2016-2026 NXP
 * All rights reserved.
 *
 * SPDX-License-Identifier: BSD-3-Clause
 */

/**
 * @file    Final_Project.c
 * @brief   Application entry point.
 */
#include <stdio.h>
#include "board.h"
#include "peripherals.h"
#include "pin_mux.h"
#include "clock_config.h"
#include "fsl_debug_console.h"
#include "serial.h"
#include "fsl_gpio.h"
#include "fsl_port.h"
#include "fsl_clock.h"
#include "pin_mux.h"

void outputs_init(void)
{
    /* Initialize the RGB LED pins configured in pin_mux.c */
    BOARD_InitLEDsPins();

    /* Enable the clock for Port C (buzzer pin) */
    CLOCK_EnableClock(kCLOCK_PortC);

    /* Configure PTC3 as a GPIO pin */
    PORT_SetPinMux(PORTC, 3U, kPORT_MuxAsGpio);

    /* Configure the buzzer pin as an output */
    gpio_pin_config_t buzzer_config = {
        .pinDirection = kGPIO_DigitalOutput,
        .outputLogic = 0U
    };

    GPIO_PinInit(GPIOC, 3U, &buzzer_config);
}

/*
   main.c - Fridge Door Alarm, SEH500

   GenAI declaration: generated with Claude (Anthropic) on 2026-12-06.
   AI generated lines : 63 - 151 ; 170 - 231
   AI generated lines :24-42

   Reviewed, tested and changed by: Illia Ivashchenko and Gabriella Onyekakie
 */

/* Onboard button SW2. Reads LOW while pressed. */

#define SW2_PORT        PORTC
#define SW2_GPIO        GPIOC
#define SW2_PIN         6U


/* Magnetic door switch on header pin D4. */

#define DOOR_PORT       PORTB
#define DOOR_GPIO       GPIOB
#define DOOR_PIN        23U

/* A plain C #define. Why it is 1 is not covered:
 * the pull-up resistor makes the pin read 1 while the switch is
 * open (door open). */
#define DOOR_OPEN_LEVEL 1U

#define TICK_US      100000U   /* PIT period: 100 ms                 */


/* States returned by alarm_update(). Same numbers as in alarm_logic.s.
   #define; the states come from the state machine idea (Module 10) */

#define STATE_CLOSED    0U   /* door closed                           */
#define STATE_OPEN_OK   1U   /* open, under half the limit  -> green  */
#define STATE_WARNING   2U   /* open, half the limit or more -> yellow */
#define STATE_ALARM     3U   /* open, limit reached -> red + buzzer   */
#define STATE_SILENCED  4U   /* alarm, buzzer stopped with SW2        */

/*Calling an assembly function from C through a prototype (Lab 6) */

extern void     alarm_init(void);
extern void     outputs_init(void);

/*  Passing arguments in r0 and r1 and getting the result back in r0. */

extern void     alarm_show(uint32_t state, uint32_t tick);
extern uint32_t alarm_update(uint32_t door_open);
extern uint32_t alarm_silence(void);
extern uint32_t alarm_get_open_seconds(void);


/*'volatile': an interrupt can change these at any moment, so the
  compiler must read them from memory every time. */

/* An interrupt can change these variables at any moment,
  so C must read them from memory every time. */

static volatile uint32_t g_ticks       = 0U;    /* +1 every 100 ms     */
static volatile bool     g_door_open   = false; /* set by door interrupt */
static volatile bool     g_sw2_pressed = false; /* set by SW2 interrupt  */

// AI generated code started
// Small hardware helpers


/* plain C; GPIO_PinRead (Lab 8) */
static bool door_pin_is_open(void)
{
    return GPIO_PinRead(DOOR_GPIO, DOOR_PIN) == DOOR_OPEN_LEVEL;
}



// Interrupt handlers
// (the names must match the vector table in startup_mk64f12.c)


/* PIT channel 0: runs every 100 ms. */
/* The real name of the PIT channel 0 interrupt in
 * the vector table (Module 7). The labs used the ConfigTools name
 *  PIT_CHANNEL_0_IRQHANDLER instead. */
void PIT0_IRQHandler(void)
{

/* Clearing the PIT flag in the handler (Labs 6 and 8);
 * plain C; Lab 8 also counted ticks in its PIT handler */
    PIT_ClearStatusFlags(PIT, kPIT_Chnl_0, kPIT_TimerFlag);
    g_ticks++;

/* __DSB() makes sure the flag is really cleared before the
 *  handler returns, so the same interrupt does not run twice. */

    __DSB();   /* make sure the flag is cleared before we return */
}


/* PORTB pins: the door switch changed (door opened or closed). */
/*  The real name of this interrupt in the vector
 *  table (Module 7). The labs used ConfigTools names like
 *  SW2_GPIOC_IRQHANDLER instead. */
void PORTB_IRQHandler(void)
{

/*  Reads which pin caused the interrupt and clears its flag.
 *  Lab 7 did the same job with GPIO_PortClearInterruptFlags,
 *  but these PORT_ functions were not used in class. */

    uint32_t flags = PORT_GetPinsInterruptFlags(DOOR_PORT);
    PORT_ClearPinsInterruptFlags(DOOR_PORT, flags);

    if ((flags & (1UL << DOOR_PIN)) != 0U)
    {
        g_door_open = door_pin_is_open();
    }

/* __DSB() makes sure the flag is really cleared before the
 *   handler returns, so the same interrupt does not run twice. */
    __DSB();
}


/* PORTC pins: SW2 was pressed. */
/*  The real name of this interrupt in the vector
 *  table (Module 7). The labs used ConfigTools names like
 *  SW2_GPIOC_IRQHANDLER instead. */
void PORTC_IRQHandler(void)
{

/* Reads which pin caused the interrupt and clears
 * its flag. Lab 7 did the same job with GPIO_PortClearInterruptFlags,
 * but these PORT_ functions were not used in class. */

    uint32_t flags = PORT_GetPinsInterruptFlags(SW2_PORT);
    PORT_ClearPinsInterruptFlags(SW2_PORT, flags);

/*  AND to test one bit (Module 8); plain C */
    if ((flags & (1UL << SW2_PIN)) != 0U)
    {
        g_sw2_pressed = true;
    }

/*  __DSB() makes sure the flag is really cleared
 *  before the handler returns, so the same interrupt does not run
 *  twice. */
    __DSB();
}



// Set-up


//plain C
static void inputs_init(void)
{

//AI generated code

// The PORT modules need their clocks on before we configure pins.
//The SDK call itself was not used in class (ConfigTools did it).

    CLOCK_EnableClock(kCLOCK_PortB);
    CLOCK_EnableClock(kCLOCK_PortC);

/*Door switch and SW2: inputs with the internal pull-up resistor,
  so they read 1 unless something connects them to GND. Setting it
 with this SDK struct is new: the labs made pin settings in ConfigTools.*/

    port_pin_config_t input_cfg = {
        .mux        = kPORT_MuxAsGpio,


/* Turns on the internal pull-up resistor, which
 * holds the pin at 1 until the switch or SW2 connects it to GND. */
        .pullSelect = kPORT_PullUp,
    };

/* A digital input for GPIO_PinInit (Lab 8) */
    gpio_pin_config_t input = {kGPIO_DigitalInput, 0U};

/* Applies the pin settings above to the door pin and
 * SW2. The labs did this in ConfigTools. */
    PORT_SetPinConfig(DOOR_PORT, DOOR_PIN, &input_cfg);
    PORT_SetPinConfig(SW2_PORT,  SW2_PIN,  &input_cfg);

/* GPIO_PinInit (Lab 8) */
    GPIO_PinInit(DOOR_GPIO, DOOR_PIN, &input);
    GPIO_PinInit(SW2_GPIO,  SW2_PIN,  &input);


    /* Pin interrupts: the door on both edges (opened or closed),
     * SW2 on the falling edge (pressed). */
/* Chooses which edge fires the interrupt: either edge for the door
 * (it fires when the door opens and when it closes), falling edge for
 *  SW2 (it fires when SW2 is pressed). The labs set up interrupts in ConfigTools. */
    PORT_SetPinInterruptConfig(DOOR_PORT, DOOR_PIN, kPORT_InterruptEitherEdge);
    PORT_SetPinInterruptConfig(SW2_PORT,  SW2_PIN,  kPORT_InterruptFallingEdge);


/* Switches the interrupt on in the NVIC The labs ticked Enable interrupt
 * request in ConfigTools instead of calling this. */
    EnableIRQ(PORTB_IRQn);
    EnableIRQ(PORTC_IRQn);
}

/* PIT channel 0 counts down from the bus clock and interrupts every
 * 100 ms. */

static void timer_init(void)
{

/* PIT set-up written in code: a 100 ms period
 * counted from the bus clock, with its interrupt on. The labs
 * made these settings in ConfigTools. */
    pit_config_t pit_cfg;
    PIT_GetDefaultConfig(&pit_cfg);
    PIT_Init(PIT, &pit_cfg);
    PIT_SetTimerPeriod(PIT, kPIT_Chnl_0,
                       (uint32_t)USEC_TO_COUNT(TICK_US, CLOCK_GetFreq(kCLOCK_BusClk)));
    PIT_EnableInterrupts(PIT, kPIT_Chnl_0, kPIT_TimerInterruptEnable);


/* Calling  Switches the interrupt on in the NVIC  */
    EnableIRQ(PIT0_IRQn);

/*  PIT_StartTimer */
    PIT_StartTimer(PIT, kPIT_Chnl_0);
}

//AI generated code ends

// Reporting state changes

// Print a line on the terminal when the state changes.
// plain C

static void report_change(uint32_t old_state, uint32_t new_state, uint32_t open_s)
{
    if (new_state == old_state)
    {
        return;
    }

    if (new_state == STATE_CLOSED)
    {
        event_start();
        serial_print("Door CLOSED after ");
        serial_print_number(open_s);
        serial_print(" s");
        event_end();
    }
    else if (old_state == STATE_CLOSED)
    {
        event_start();
        serial_print("Door OPENED");
        event_end();
    }

    if (new_state == STATE_WARNING)
    {
        event_start();
        serial_print("Warning: door open for ");
        serial_print_number(alarm_get_open_seconds()); /* assembly */
        serial_print(" s");
        event_end();
    }
    else if (new_state == STATE_ALARM)
    {
        event_start();
        serial_print("ALARM! Door open for ");
        serial_print_number(alarm_get_open_seconds()); /* assembly */
        serial_print(" s. Press SW2 to silence.");
        event_end();
    }
}

// Main program


/* plain C; BOARD_InitBootPins and BOARD_InitBootClocks come from
 the project wizard, as in the labs; calling the set-up functions,
 where outputs_init and alarm_init are assembly; the while (1) loop */
int main(void)
{
    BOARD_InitBootPins();   // pin set-up made by the project wizard
    BOARD_InitBootClocks(); // clock set-up made by the project wizard

    outputs_init(); // assembly: LED and buzzer pins, LED off, buzzer quiet
    inputs_init();
    timer_init();
    serial_init();
    alarm_init(); // assembly: default limit, clear statistics

    g_door_open = door_pin_is_open(); // read the door once at start-up

    serial_print("\r\n=== Fridge Door Alarm (FRDM-K64F) ===\r\n");
    print_help();

    uint32_t done_ticks = g_ticks;      // ticks already handled
    uint32_t last_state = STATE_CLOSED;

    while (1)
    {
        // 1. Commands typed in the terminal.
        serial_poll();

        /* 2. SW2 silences the alarm (bounces are harmless: the
           assembly only reports the first press of each alarm). */
        if (g_sw2_pressed)
        {
            g_sw2_pressed = false;

/* one press can register several times. alarm_silence only returns 1
   for the first press of each alarm, so the extra ones are ignored. */

            if (alarm_silence() == 1U) // assembly
            {

                event_start();
                serial_print("Alarm silenced. It resets when the door closes.");
                event_end();
            }
        }

        /* 3. Every 100 ms tick: update the state machine, show the new
              state on the LED and buzzer (both in assembly), then report
              any change on the terminal. */
        while (done_ticks != g_ticks)
        {
            done_ticks++;
            uint32_t open_s = alarm_get_open_seconds();              /* assembly */
            uint32_t state  = alarm_update(g_door_open ? 1U : 0U);   /* assembly */
            alarm_show(state, done_ticks);                           /* assembly */
            report_change(last_state, state, open_s);
            last_state = state;
        }
    }
}
