import { describe, expect, it } from "vitest";
import { inventoryCsv, parseInventoryCsv } from "@/lib/stockflow-csv";

describe("inventory CSV helpers",()=>{
  it("round trips quoted fields",()=>{
    const input=[{name:'Paper, premium',sku:"P-1",category:'Stationery "A"',quantity:4,unit:"ream",cost_price:12,selling_price:18,reorder_level:2}];
    expect(parseInventoryCsv(inventoryCsv(input))).toEqual(input);
  });
  it("rejects missing required columns",()=>{
    expect(()=>parseInventoryCsv("name,sku\nPaper,P-1")).toThrow("Required column missing: quantity");
  });
  it("rejects negative stock quantities",()=>{
    expect(()=>parseInventoryCsv("name,sku,quantity\nPaper,P-1,-2")).toThrow("Invalid data on row 2");
  });
});
