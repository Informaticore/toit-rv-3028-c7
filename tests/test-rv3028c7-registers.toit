import .testoiteron
import rv-3028-c7
import rv-3028-c7.alarm show Alarm
import rv-3028-c7.clock-interrupt-mask show ClockInterruptMask
import rv-3028-c7.eeprom-backup show EEPROMBackup
import rv-3028-c7.event-control show EventControl
import rv-3028-c7.registers as reg
import serial

/** Registers that keep the written values. */
class FakeRegisters extends serial.Registers:
  values/ByteArray := ByteArray 0x38
  reads/int := 0

  read-bytes address/int count/int -> ByteArray:
    reads++
    return values.copy address (address + count)

  read-bytes address/int count/int [failure] -> ByteArray:
    return read-bytes address count

  write-bytes address data:
    values.replace address data

class TestRV3028C7Registers implements TestCase:

  run:
    test-now
    test-alarm
    test-count-down-timer
    test-eeprom-backup
    test-event-control
    test-clock-interrupt-mask

  test-now:
    print "test-now"
    registers := FakeRegisters
    rtc := rv-3028-c7.RV-3028-C7 registers
    time := Time.local 2024 12 31 23 59 58
    rtc.set time
    registers.reads = 0
    assertEquals time rtc.now
    // The time must be read at once, as it could change between two reads.
    assertEquals 1 registers.reads

  test-alarm:
    print "test-alarm"
    registers := FakeRegisters
    rtc := rv-3028-c7.RV-3028-C7 registers
    values := : registers.values[reg.MINUTES-ALARM..reg.WEEKDAY-DATE-ALARM + 1]
    rtc.alarm (Alarm --minutes=45 --hours=23 --weekday-date=31)
    assertEquals #[0x45, 0x23, 0x31] values.call
    // The fields of the previous alarm must not be used.
    rtc.alarm (Alarm --minutes=10)
    assertEquals #[0x10, 0x80, 0x80] values.call

  test-count-down-timer:
    print "test-count-down-timer"
    registers := FakeRegisters
    rtc := rv-3028-c7.RV-3028-C7 registers
    check := : | value/int frequency/int |
      actual := registers.values[reg.TIMER-VALUE-0] | (registers.values[reg.TIMER-VALUE-1] << 8)
      assertEquals value actual
      assertEquals frequency (registers.values[reg.CONTROL-1] & 3)
    rtc.count-down-timer --ms=500
    check.call 2048 0
    rtc.count-down-timer --s=1
    check.call 64 1
    rtc.count-down-timer --s=64
    check.call 64 2
    rtc.count-down-timer --m=70
    check.call 70 3
    (List 4026: it + 70).do: | minutes/int |
      result := rtc.calculate-time-value-frequency 0 0 minutes
      if result[0] != minutes: throw "Expected $minutes, but was $result[0]"
    assertException (catch: rtc.count-down-timer --m=4096)

  test-eeprom-backup:
    print "test-eeprom-backup"
    backup := EEPROMBackup 0
    backup.backup-switchover-mode EEPROMBackup.SWITCHOVER-DSM
    backup.trickle-charge-series-resistor EEPROMBackup.TCR-15k
    assertEquals 0b0111 backup.eeprom-backup
    assertEquals EEPROMBackup.TCR-15k backup.trickle-charge-series-resistor
    assertEquals EEPROMBackup.SWITCHOVER-DSM backup.backup-switchover-mode
    assertException (catch: backup.trickle-charge-series-resistor 4)

  test-event-control:
    print "test-event-control"
    control := EventControl
    control.event-filtering-time-interval EventControl.EVI-SAMPLING-8HZ
    assertEquals 0x30 control.event-control
    assertEquals EventControl.EVI-SAMPLING-8HZ control.event-filtering-time-interval

  test-clock-interrupt-mask:
    print "test-clock-interrupt-mask"
    mask := ClockInterruptMask
    mask.enable-clock-output-periodic-time-update true
    assertEquals 1 mask.clock-interrupt-mask
    mask.enable-clock-output-periodic-countdown-timer true
    assertEquals 3 mask.clock-interrupt-mask

main:
  test := TestRV3028C7Registers
  test.run
