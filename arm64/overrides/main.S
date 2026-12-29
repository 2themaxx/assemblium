//@ override _start
// Linux and Android entry: the kernel leaves argc, argv, envp and auxv at SP.
_start:
    bl __rt_start
    b assemblium_main
