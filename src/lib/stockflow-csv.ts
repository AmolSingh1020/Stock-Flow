export type CSVProduct = {name:string;sku:string;category:string;quantity:number;unit:string;cost_price:number;selling_price:number;reorder_level:number};
const required = ["name","sku","quantity"] as const;
export function parseInventoryCsv(text:string):CSVProduct[] {
  const lines=text.replace(/^\\uFEFF/,"").split(/\\r?\\n/).filter(line=>line.trim());
  if(lines.length<2)throw new Error("CSV has no data rows.");
  const headers=lines[0].split(",").map(v=>v.trim().toLowerCase().replace(/^"|"$/g,""));
  for(const h of required)if(!headers.includes(h))throw new Error(`Required column missing: ${h}`);
  return lines.slice(1).map((line,i)=>{
    const cols=line.match(/(?:^|,)(?:"((?:[^"]|"")*)"|([^,]*))/g)?.map(v=>v.replace(/^,/,"").replace(/^"|"$/g,"").replace(/""/g,'"'))??line.split(",");
    const row=Object.fromEntries(headers.map((h,j)=>[h,(cols[j]??"").trim()]));
    const quantity=Number(row.quantity);
    if(!row.name||!row.sku||!Number.isFinite(quantity)||quantity<0)throw new Error(`Invalid data on row ${i+2}`);
    return {name:row.name,sku:row.sku,category:row.category??"",quantity,unit:row.unit||"pcs",cost_price:Number(row.cost_price||0),selling_price:Number(row.selling_price||0),reorder_level:Number(row.reorder_level||0)};
  });
}
export function inventoryCsv(items:CSVProduct[]):string {
  const headers=["name","sku","category","quantity","unit","cost_price","selling_price","reorder_level"];
  const escape=(v:unknown)=>{const s=String(v??"");return /[",\\n]/.test(s)?'"'+s.replace(/"/g,'""')+'"':s;};
  return [headers.join(","),...items.map(p=>headers.map(h=>escape(p[h as keyof CSVProduct])).join(","))].join("\\n");
}
