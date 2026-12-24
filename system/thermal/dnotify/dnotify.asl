/*
 * Adds one ACPI method, \DNTF, that sends the MX350 the same power-state
 * signal the embedded controller would: 0xD1 = full power ... 0xD5 = lowest.
 * Call it with acpi_call:  echo '\DNTF 0xD3' > /proc/acpi/call
 */
DefinitionBlock ("", "SSDT", 2, "DAYA", "DNOTIFY", 0x00000001)
{
    External (\_SB.PC00.PEG0.PEGP, DeviceObj)

    Method (\DNTF, 1, Serialized)
    {
        If ((Arg0 >= 0xD1) && (Arg0 <= 0xD5))
        {
            Notify (\_SB.PC00.PEG0.PEGP, Arg0)
            Return (Arg0)
        }
        Return (Zero)
    }
}
