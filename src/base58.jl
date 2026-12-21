# Simple Base58 implementation (GMP-free, trim-safe)
module Base58

const ALPHABET = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
const _ALPHABET_BYTES = codeunits(ALPHABET)
const INDEXES = Dict{Char, Int}()
const _DECODE_TABLE = let tbl = fill(Int8(-1), 128)
    for (i, c) in enumerate(ALPHABET)
        INDEXES[c] = i - 1
        tbl[Int(UInt8(c)) + 1] = Int8(i - 1)
    end
    Tuple(tbl)
end

function encode(input::AbstractVector{UInt8})::String
    n = length(input)
    n == 0 && return ""

    # Count leading zeroes
    zero_count = 0
    @inbounds while zero_count < n && input[zero_count + 1] == 0x00
        zero_count += 1
    end

    if zero_count == n
        # explicit byte fill, not "1"^n: repeat(::String, ::Int) doesn't resolve
        # under `juliac --trim`
        return String(fill(UInt8('1'), zero_count))
    end

    rem_len = n - zero_count
    if rem_len <= 16
        # Fast path for up to 128 bits (UID2, UID4, UID8, UID16): pure UInt128
        # division avoids BigInt/GMP and allocates only the output buffer.
        val = UInt128(0)
        @inbounds for i in (zero_count + 1):n
            val = (val << 8) | UInt128(input[i])
        end
        # 58^22 > 2^128, so at most 22 Base58 digits are needed.
        buf = Vector{UInt8}(undef, 22)
        used = 0
        @inbounds while val > 0
            val, rem = divrem(val, UInt128(58))
            used += 1
            buf[used] = _ALPHABET_BYTES[Int(rem) + 1]
        end
        out = Vector{UInt8}(undef, zero_count + used)
        @inbounds for i in 1:zero_count
            out[i] = UInt8('1')
        end
        @inbounds for i in 1:used
            out[zero_count + i] = buf[used - i + 1]
        end
        return String(out)
    end

    # Arbitrary-length base-256 to base-58 conversion without BigInt/GMP.
    # log(256) / log(58) ≈ 1.3657 < 1.38.
    digits = zeros(UInt8, (rem_len * 138) ÷ 100 + 2)
    used = 0
    @inbounds for i in (zero_count + 1):n
        carry = UInt32(input[i])
        j = 1
        while j <= used || carry != 0
            val = UInt32(digits[j]) * UInt32(256) + carry
            digits[j] = UInt8(val % UInt32(58))
            carry = val ÷ UInt32(58)
            j += 1
        end
        used = j - 1
    end

    out = Vector{UInt8}(undef, zero_count + used)
    @inbounds for i in 1:zero_count
        out[i] = UInt8('1')
    end
    @inbounds for i in 1:used
        out[zero_count + i] = _ALPHABET_BYTES[Int(digits[used - i + 1]) + 1]
    end
    return String(out)
end

function decode(input::AbstractString)::Vector{UInt8}
    isempty(input) && return UInt8[]

    # Arbitrary-length base-58 to base-256 conversion without BigInt/GMP.
    # log(58) / log(256) ≈ 0.7322 < 0.733.
    zero_count = 0
    leading = true
    bytes = zeros(UInt8, (ncodeunits(input) * 733) ÷ 1000 + 2)
    used = 0

    for c in input
        cu = UInt32(c)
        digit = cu < UInt32(128) ? Int(_DECODE_TABLE[Int(cu) + 1]) : -1
        if digit < 0
            throw(ArgumentError("Invalid Base58 character: $c"))
        end
        if leading
            if digit == 0
                zero_count += 1
                continue
            end
            leading = false
        end
        carry = UInt32(digit)
        j = 1
        @inbounds while j <= used || carry != 0
            val = UInt32(bytes[j]) * UInt32(58) + carry
            bytes[j] = UInt8(val & UInt32(0xff))
            carry = val >> 8
            j += 1
        end
        used = j - 1
    end

    if used == 0
        return zeros(UInt8, zero_count)
    end

    out = Vector{UInt8}(undef, zero_count + used)
    @inbounds for i in 1:zero_count
        out[i] = 0x00
    end
    @inbounds for i in 1:used
        out[zero_count + i] = bytes[used - i + 1]
    end
    return out
end

end # module
