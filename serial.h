/*
 * serial.h
 *
 *  Created on: Dec. 7, 2026
 *      Author: onyek
 */
//This file was written by chatgbt from line 13-22
#ifndef SERIAL_H
#define SERIAL_H

#include <stdint.h>

void serial_init(void);
void serial_poll(void);
void serial_print(const char *text);
void serial_print_number(uint32_t number);
void print_help(void);

void event_start(void);
void event_end(void);

#endif
