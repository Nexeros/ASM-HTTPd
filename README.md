# ASM-HTTPd: An HTTP/1.1 Server in Pure Assembly

An extremely minimalist, yet fully functional HTTP/1.1 server written in pure assembly language (NASM) for the x86-64 Linux platform. This project serves as an exercise in low-level programming, demonstrating how to accomplish networking tasks using only system calls, without any external libraries.

## What is it?

This code implements an iterative HTTP server that listens on port **8080**. Upon launch, the server loads a file named `site.html` into memory and then enters a loop to accept incoming connections. For each received HTTP request, the server responds by sending the content of the pre-loaded `site.html` file along with basic HTTP/1.1 headers.

## Why is this unusual?

Writing network applications like a web server in assembly language is **highly unconventional**. In modern software development, such tasks are handled by high-level languages (Python, Go, Rust, Java, C#) or, at the very least, languages with rich standard libraries (C, C++).

Reasons why this project is a curiosity:
1.  **Maximum Performance, Minimal Overhead**: The code executes only the instructions that are absolutely necessary. There are no abstraction layers, interpreters, garbage collectors, or libraries. Every CPU cycle is dedicated to the server's logic.
2.  **Complexity and Difficulty**: Manually managing buffers, pointers, and system calls is complex and prone to errors. Tasks that are a single line of code in high-level languages (e.g., converting a number to a string) require implementing entire algorithms here.
3.  **Educational Value**: This project is a fantastic learning tool. It reveals how network communication works at the lowest level in a Linux system, how files are handled, and how protocols like HTTP function. It's a journey into the very foundations of computer science.
4.  **Lack of Portability**: The code is tightly coupled with the **x86-64** architecture and the **Linux kernel** (due to specific system call numbers). It will not run on Windows, macOS, or any other CPU architecture without substantial modifications.

## Code Analysis with Comments

Below is the code with added comments that explain its functionality step-by-step.

```asm
; === CONSTANT DEFINITIONS ===
%define BODY_MAX    8192         ; Maximum size of the `site.html` file we can load
%define LEN_BUF       16         ; Space in the buffer for the ASCII representation of Content-Length

; System call numbers for Linux x86-64
%define SYS_READ       0
%define SYS_WRITE      1
%define SYS_OPEN       2
%define SYS_CLOSE      3
%define SYS_EXIT      60

; Socket-related syscalls
%define SYS_SOCKET    41
%define SYS_CONNECT   42
%define SYS_ACCEPT    43
%define SYS_BIND      49
%define SYS_LISTEN    50

; Flags for the open syscall
%define O_RDONLY       0

; === INITIALIZED DATA SECTION ===
section .data
    filename db "site.html", 0  ; Name of the file to serve, null-terminated

    ; The complete HTTP response, prepared as a template
    response:
        db "HTTP/1.1 200 OK", 13,10
        db "Content-Type: text/html", 13,10
        db "Content-Length: "
    len_placeholder:
        times LEN_BUF db ' '       ; Reserve space for the content length digits (filled with spaces)
        db 13,10,13,10             ; Double CRLF signifying the end of headers
    body_placeholder:
        times BODY_MAX db 0        ; Buffer where the content of `site.html` will be loaded

    ; sockaddr_in structure for binding the socket
    sockaddr:
        dw 2                       ; Address Family: AF_INET (IPv4)
        dw 0x901F                  ; Port 8080 in network byte order (big-endian)
        dd 0                       ; IP Address: INADDR_ANY (0.0.0.0), listen on all interfaces
        dq 0                       ; Padding to 16 bytes, as required by the syscall

; === UNINITIALIZED DATA SECTION ===
section .bss
    reqbuf  resb 2048              ; Buffer for the incoming HTTP request from the client

; === CODE SECTION ===
section .text
global _start

_start:
    ; --- Step 1: Read the `site.html` file into memory ---
    mov     rax, SYS_OPEN
    lea     rdi, [rel filename]    ; Arg 1: pointer to the filename
    xor     rsi, rsi               ; Arg 2: flags (O_RDONLY = 0)
    xor     rdx, rdx               ; Arg 3: mode (irrelevant for O_RDONLY)
    syscall                        ; Invoke the open() syscall
    mov     r12, rax               ; Store the file descriptor in r12

    mov     rax, SYS_READ
    mov     rdi, r12               ; Arg 1: file descriptor
    lea     rsi, [rel body_placeholder] ; Arg 2: destination buffer
    mov     rdx, BODY_MAX          ; Arg 3: maximum number of bytes to read
    syscall                        ; Invoke the read() syscall
    mov     r13, rax               ; Store the number of bytes read in r13

    mov     rax, SYS_CLOSE
    mov     rdi, r12               ; Arg 1: file descriptor to close
    syscall                        ; Invoke the close() syscall

    ; --- Step 2: Prepare the HTTP response template ---
    mov     rax, r13               ; Get the file size (returned by read)
    lea     rdi, [rel len_placeholder] ; Point to the location for Content-Length in the header
    call    uitoa10_no_null_pad    ; Convert the size to ASCII and insert it into the header

    ; Calculate the total size of the response (headers + body)
    lea     r15, [rel body_placeholder] ; r15 = address of the end of the response body
    add     r15, r13
    lea     r14, [rel response]    ; r14 = address of the start of the response
    sub     r15, r14               ; r15 = total size (end address - start address)

    ; --- Step 3: Create and configure the listening socket ---
    mov     rax, SYS_SOCKET
    mov     rdi, 2                 ; Arg 1: domain (AF_INET)
    mov     rsi, 1                 ; Arg 2: type (SOCK_STREAM - for TCP)
    xor     rdx, rdx               ; Arg 3: protocol (0)
    syscall                        ; Invoke the socket() syscall
    mov     r12, rax               ; Store the listening socket's descriptor in r12

    mov     rax, SYS_BIND
    mov     rdi, r12               ; Arg 1: socket descriptor
    lea     rsi, [rel sockaddr]    ; Arg 2: pointer to the address structure
    mov     rdx, 16                ; Arg 3: size of the address structure
    syscall                        ; Invoke the bind() syscall

    mov     rax, SYS_LISTEN
    mov     rdi, r12               ; Arg 1: socket descriptor
    mov     rsi, 10                ; Arg 2: backlog (max number of pending connections)
    syscall                        ; Invoke the listen() syscall

; --- Step 4: Main Server Loop - Accept Connections ---
.accept_loop:
    mov     rax, SYS_ACCEPT
    mov     rdi, r12               ; Arg 1: listening socket descriptor
    xor     rsi, rsi               ; Arg 2: sockaddr struct (optional, NULL here)
    xor     rdx, rdx               ; Arg 3: struct size (optional, NULL here)
    syscall                        ; Wait for a connection and accept it
    mov     rbx, rax               ; Store the client's socket descriptor in rbx

    ; Read the request from the client (its content is ignored in this code)
    mov     rax, SYS_READ
    mov     rdi, rbx               ; Client socket descriptor
    lea     rsi, [rel reqbuf]      ; Buffer for the request
    mov     rdx, 2048              ; Buffer size
    syscall

    ; Send the pre-prepared HTTP response
    mov     rax, SYS_WRITE
    mov     rdi, rbx               ; Client socket descriptor
    lea     rsi, [rel response]    ; Pointer to the data to be sent
    mov     rdx, r15               ; Total size of the response (calculated earlier)
    syscall

    ; Close the connection with the client
    mov     rax, SYS_CLOSE
    mov     rdi, rbx
    syscall

    jmp     .accept_loop           ; Go back and wait for the next connection


; --- Helper Function: Converts an unsigned integer to decimal ASCII ---
; Input: RAX = number, RDI = pointer to destination buffer
; Clobbers: RAX, RBX, RCX, RDX, R8, RSI
uitoa10_no_null_pad:
    test    rax, rax
    jnz     .conv                  ; If rax == 0, place '0' and return
    mov     byte [rdi], '0'
    ret
.conv:
    sub     rsp, 32                ; Make space on the stack for the reversed digits
    mov     rbx, rsp
    mov     rcx, 10                ; Divisor
.rev:
    xor     rdx, rdx               ; Clear the upper 64 bits for the division operation
    div     rcx                    ; RDX:RAX / RCX -> RAX=quotient, RDX=remainder
    add     dl, '0'                ; Convert remainder (0-9) to ASCII character ('0'-'9')
    mov     [rbx], dl              ; Store the digit on the stack
    inc     rbx
    test    rax, rax
    jnz     .rev                   ; Repeat until the number is zero

    ; The digits are on the stack in reverse order. Now, copy them.
.copy:
    dec     rbx                    ; Move the pointer to the last digit stored
    mov     al, [rbx]              ; Read the digit
    mov     [rdi], al              ; Write it to the destination buffer
    inc     rdi
    cmp     rbx, rsp               ; Have we reached the beginning of the stack?
    jne     .copy                  ; If not, continue copying

    add     rsp, 32                ; Clean up the stack
    ret
```

## Compilation and Running

To compile this code, you need the **NASM** assembler and the **ld** linker (part of the binutils package), which are standard in most Linux distributions.

1.  **Create the `site.html` file**:
    In the same directory as the source code, create a file named `site.html` with some content, for example:
    ```html
    <!DOCTYPE html>
    <html>
    <head>
        <title>Server in ASM!</title>
    </head>
    <body>
        <h1>Hello, World!</h1>
        <p>This page was served by a web server written 100% in x86-64 assembly.</p>
    </body>
    </html>
    ```

2.  **Compile the code**:
    Open a terminal and execute the following commands:
    ```bash
    # Change the .asm filename if yours is different
    nasm -f elf64 -o server.o server.asm
    ld -o server server.o
    ```
    *   `nasm -f elf64 ...` assembles the code into an ELF64 object file (`server.o`).
    *   `ld ...` links the object file to create an executable (`server`).

3.  **Run the server**:
    ```bash
    ./server
    ```
    The server will start and listen on port 8080. It will not display any messages.

4.  **Test the server**:
    Open a web browser and navigate to `http://localhost:8080` or use a command-line tool like `curl`:
    ```bash
    curl -v http://localhost:8080
    ```
    You should see the content of your `site.html` file along with the HTTP headers.

## Future Development Plans

The current implementation is very basic. Here are several ideas for its development to make the project more versatile and powerful while retaining its low-level nature:

### 1. Increasing Versatility

*   **Dynamic File Serving**: Instead of hard-coding `site.html`, the server could parse the path from the HTTP request (e.g., `GET /index.html HTTP/1.1`) and serve the corresponding file from a specified directory (e.g., `/var/www`). This requires implementing a simple parser for the request line.
*   **MIME Type Handling**: Based on the requested file's extension (`.css`, `.js`, `.jpg`, `.png`), the server could set the correct `Content-Type` header. This would require a small lookup table mapping extensions to MIME types.
*   **Error Handling**: What if a file doesn't exist? The current server would likely crash or send an empty response. It should be improved to send proper error responses, such as `404 Not Found` or `500 Internal Server Error`.
*   **Concurrency**: The current server is iterative—it handles only one client at a time. To serve multiple clients simultaneously, one of the following models could be implemented:
    *   **Forking**: For each new connection, create a new process using the `fork()` system call. Simple, but not very efficient.
    *   **Threading**: Use `clone()` to create threads (more complex in pure assembly).
    *   **Asynchronous (Event-Driven)**: Use system calls like `epoll` to manage multiple connections in a single, non-blocking thread. This is the most efficient but also the most difficult approach.

### 2. Adding an Active Backend
*   **Built-in Simple API Router**: The server would have built-in logic for specific paths. For example, a `GET /api/status` request could trigger an internal assembly function that generates a JSON response with the server's current time or other stats. This requires more advanced request parsing and logic for dynamic response generation.
