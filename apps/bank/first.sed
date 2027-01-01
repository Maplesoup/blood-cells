# The bank before it had currencies and postcodes, as release 1.
s/, post: str }/ }/
s/currency: str, //
s/payments: u64 = 0, //
s/currency: "GBP", //
s/, post: "LS1"//
s/, post: "YO1"//
s/; s.payments += 1//
/fn rename/d
s/ ${s.homes\[0\].post}; ${s.ref}; ${s.currency}/; ${s.ref}/
s/Leeds unknown; account number $i; GBP/Leeds; account number $i/
s/ME: u64 = 2u64/ME: u64 = 1u64/
