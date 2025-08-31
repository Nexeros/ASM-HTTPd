%define BODY_MAX    8192
%define LEN_BUF       16

%define SYS_READ       0
%define SYS_WRITE      1
%define SYS_OPEN       2
%define SYS_CLOSE      3
%define SYS_EXIT      60

%define SYS_SOCKET    41
%define SYS_CONNECT   42
%define SYS_ACCEPT    43
%define SYS_BIND      49
%define SYS_LISTEN    50

%define O_RDONLY       0

section .data
    filename db "site.html", 0

    response:
        db "HTTP/1.1 200 OK", 13,10
        db "Content-Type: text/html", 13,10
        db "Content-Length: "
    len_placeholder:
        times LEN_BUF db ' '       
        db 13,10,13,10             
    body_placeholder:
        times BODY_MAX db 0        

    sockaddr:
        dw 2                       
        dw 0x901F                  
        dd 0                       
        dq 0                       

section .bss
    reqbuf  resb 2048

section .text
global _start

_start:
    mov     rax, SYS_OPEN
    lea     rdi, [rel filename]
    xor     rsi, rsi               
    xor     rdx, rdx
    syscall
    mov     r12, rax               

    mov     rax, SYS_READ
    mov     rdi, r12
    lea     rsi, [rel body_placeholder]
    mov     rdx, BODY_MAX
    syscall
    mov     r13, rax               

    mov     rax, SYS_CLOSE
    mov     rdi, r12
    syscall

    mov     rax, r13
    lea     rdi, [rel len_placeholder]
    call    uitoa10_no_null_pad    

    lea     r15, [rel body_placeholder]
    add     r15, r13
    lea     r14, [rel response]
    sub     r15, r14               

    mov     rax, SYS_SOCKET
    mov     rdi, 2                 
    mov     rsi, 1                
    xor     rdx, rdx              
    syscall
    mov     r12, rax             

    mov     rax, SYS_BIND
    mov     rdi, r12
    lea     rsi, [rel sockaddr]
    mov     rdx, 16
    syscall

    mov     rax, SYS_LISTEN
    mov     rdi, r12
    mov     rsi, 10             
    syscall

.accept_loop:
    mov     rax, SYS_ACCEPT
    mov     rdi, r12
    xor     rsi, rsi
    xor     rdx, rdx
    syscall
    mov     rbx, rax           

    mov     rax, SYS_READ
    mov     rdi, rbx
    lea     rsi, [rel reqbuf]
    mov     rdx, 2048
    syscall

    mov     rax, SYS_WRITE
    mov     rdi, rbx
    lea     rsi, [rel response]
    mov     rdx, r15          
    syscall

    mov     rax, SYS_CLOSE
    mov     rdi, rbx
    syscall

    jmp     .accept_loop


uitoa10_no_null_pad:
    test    rax, rax
    jnz     .conv
    mov     byte [rdi], '0'
    ret
.conv:
    sub     rsp, 32
    mov     rbx, rsp
    mov     rcx, 10
.rev:
    xor     rdx, rdx
    div     rcx
    add     dl, '0'
    mov     [rbx], dl
    inc     rbx
    test    rax, rax
    jnz     .rev

    mov     r8, rbx
    mov     rsi, rsp
.copy:
    dec     rbx
    mov     al, [rbx]
    mov     [rdi], al
    inc     rdi
    cmp     rbx, rsi
    jne     .copy

    add     rsp, 32
    ret
