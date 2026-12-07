; cpu186.asm - instructions that scripts/check-8086 must reject: each
; needs an 80186 or later. tests/check-8086.sh assembles this with wasm
; and expects one finding per instruction, in order.
.386
_TEXT segment byte public use16 'CODE'
    assume cs:_TEXT
    public cpu186
cpu186 proc near
    push 1234h              ; immediate push (186)
    pusha                   ; 186
    popa                    ; 186
    enter 4, 0              ; 186
    leave                   ; 186
    shl ax, 3               ; shift count other than 1 or cl (186)
    imul ax, bx, 3          ; multi-operand imul (186)
    mov eax, ebx            ; 32-bit registers (386)
    mov ax, fs              ; FS (386)
    movzx ax, bl            ; 386
    ret
cpu186 endp
_TEXT ends
end
