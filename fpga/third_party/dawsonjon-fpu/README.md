# Verilog floating-point dependencies

Jonathan P Dawson wrote these four Verilog modules. Each file here matches both the FPGA archive and the corresponding upstream file byte for byte. The source links point to commit `c45d5e0a9f1b7e945e2be6770dbc1203825a05c4`. The upstream MIT license and the individual file notices are included. [Upstream revision](https://github.com/dawsonjon/fpu/tree/c45d5e0a9f1b7e945e2be6770dbc1203825a05c4) · [Included license](COPYING.txt) · [Upstream license](https://github.com/dawsonjon/fpu/blob/c45d5e0a9f1b7e945e2be6770dbc1203825a05c4/COPYING.txt)

| Upstream file | SHA-256 |
| --- | --- |
| [double_adder.v](https://github.com/dawsonjon/fpu/blob/c45d5e0a9f1b7e945e2be6770dbc1203825a05c4/double_adder/double_adder.v) | `fab4f4ccd43c8d45077c51e75687fcc4438903d08cb01d6360f33374978864cc` |
| [double_divider.v](https://github.com/dawsonjon/fpu/blob/c45d5e0a9f1b7e945e2be6770dbc1203825a05c4/double_divider/double_divider.v) | `f8550187ea0f0d47c28de554d3782a50d1722c1b7dfb0b35811a806eb10eca98` |
| [double_multiplier.v](https://github.com/dawsonjon/fpu/blob/c45d5e0a9f1b7e945e2be6770dbc1203825a05c4/double_multiplier/double_multiplier.v) | `c796177fcc5a8256eba8fd8eda59e0ae19371c63485dace0ecc3df2284a7a14c` |
| [double_to_float.v](https://github.com/dawsonjon/fpu/blob/c45d5e0a9f1b7e945e2be6770dbc1203825a05c4/double_to_float/double_to_float.v) | `7d364aed1c6e785a43e3139872f885c727aaf4c6b7bd816c37dd98cbdd60936e` |

The processor's separate [combinational float-to-double converter](../../integration/float_to_double.v) comes from the FPGA project.
