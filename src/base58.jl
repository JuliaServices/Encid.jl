module Base58

const ALPHABET = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
const _DECODE_TABLE = let table = fill(Int8(-1), 128)
    for (i, c) in enumerate(ALPHABET)
        table[Int(c) + 1] = Int8(i - 1)
    end
    Tuple(table)
end

# The conversion buffer starts with the leading zero bytes, followed by
# least-significant digits first. Each step consumes one input digit.
@inline function _append_digit!(digits::Vector{UInt8}, start::Int, digit::Int,
                                from_base::Int, to_base::Int)
    carry = digit
    @inbounds for j in start:length(digits)
        carry, remainder = divrem(from_base * Int(digits[j]) + carry, to_base)
        digits[j] = UInt8(remainder)
    end
    while carry != 0
        carry, remainder = divrem(carry, to_base)
        push!(digits, UInt8(remainder))
    end
end

function encode(input::AbstractVector{UInt8})::String
    leading = 0
    for byte in input
        iszero(byte) || break
        leading += 1
    end
    remaining = length(input) - leading
    out = fill(UInt8('1'), leading)
    remaining == 0 && return String(out)
    # Two bytes need at most three digits. This is only a capacity hint.
    sizehint!(out, leading + remaining + cld(remaining, 2))
    first_byte = firstindex(input) + leading
    if remaining <= sizeof(UInt128)
        value = UInt128(0)
        for i in first_byte:lastindex(input)
            value = (value << 8) | input[i]
        end
        while !iszero(value)
            value, digit = divrem(value, UInt128(58))
            push!(out, codeunit(ALPHABET, Int(digit) + 1))
        end
    else
        for i in first_byte:lastindex(input)
            _append_digit!(out, leading + 1, Int(input[i]), 256, 58)
        end
        for j in (leading + 1):length(out)
            out[j] = codeunit(ALPHABET, Int(out[j]) + 1)
        end
    end
    reverse!(out, leading + 1)
    return String(out)
end

function decode(input::AbstractString)::Vector{UInt8}
    bytes = sizehint!(UInt8[], ncodeunits(input))
    leading = 0
    for c in input
        digit = isascii(c) ? Int(_DECODE_TABLE[Int(c) + 1]) : -1
        digit >= 0 || throw(ArgumentError("Invalid Base58 character: $c"))
        if digit == 0 && length(bytes) == leading
            push!(bytes, 0x00)
            leading += 1
        else
            _append_digit!(bytes, leading + 1, digit, 58, 256)
        end
    end
    reverse!(bytes, leading + 1)
    return bytes
end

end # module
