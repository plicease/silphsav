; cpu8086.asm - 8086 instructions, including the forms that look like
; the ones scripts/check-8086 rejects: tests/check-8086.sh expects no
; finding.
.8086
_TEXT segment byte public use16 'CODE'
    assume cs:_TEXT
    public cpu8086
cpu8086 proc near
    push ax
    push es
    push word ptr [bx]
    pop ax
    shl ax, 1
    shr ax, cl
    rcl word ptr [bx], 1
    imul bx
    rep movsb
    repne scasb
    lock xchg ax, [bx]
    mov ax, ds
    xlat
    cwd
    ret
cpu8086 endp
_TEXT ends
end
