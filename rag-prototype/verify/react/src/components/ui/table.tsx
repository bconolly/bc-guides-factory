import * as React from "react";

export const Table = (p: React.ComponentProps<"table">) => <table data-slot="table" {...p} />;
export const TableHeader = (p: React.ComponentProps<"thead">) => <thead {...p} />;
export const TableBody = (p: React.ComponentProps<"tbody">) => <tbody {...p} />;
export const TableRow = (p: React.ComponentProps<"tr">) => <tr {...p} />;
export const TableHead = (p: React.ComponentProps<"th">) => <th {...p} />;
export const TableCell = (p: React.ComponentProps<"td">) => <td {...p} />;
export const TableCaption = (p: React.ComponentProps<"caption">) => <caption {...p} />;
