// ---
// id: react-dialog-optimistic-rename
// kind: snippet
// framework: [react, shadcn, tanstack-query]
// title: shadcn Dialog edit flow with a TanStack Query optimistic update and rollback
// when_to_use: Editing an item in a shadcn Dialog and updating the cached list immediately (optimistic update) with useMutation - onMutate cancels queries and snapshots the cache, onError rolls back and shows an error, onSettled invalidates; the dialog closes on submit.
// deps: {react: "19", "@tanstack/react-query": "5", "@radix-ui/react-dialog": "1"}
// ---
import * as React from "react";
import { useMutation, useQueryClient } from "@tanstack/react-query";

import { Button } from "@/components/ui/button";
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
  DialogTrigger,
} from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";

export type Item = { id: number; name: string };
export const itemsKey = ["items"] as const;

export function useRenameItem(rename: (id: number, name: string) => Promise<Item>) {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ id, name }: { id: number; name: string }) => rename(id, name),
    onMutate: async ({ id, name }) => {
      await qc.cancelQueries({ queryKey: itemsKey }); // stop in-flight refetches overwriting us
      const previous = qc.getQueryData<Item[]>(itemsKey);
      qc.setQueryData<Item[]>(itemsKey, (old) => old?.map((it) => (it.id === id ? { ...it, name } : it)));
      return { previous };
    },
    onError: (_err, _vars, context) => {
      if (context?.previous) qc.setQueryData(itemsKey, context.previous);
    },
    onSettled: () => qc.invalidateQueries({ queryKey: itemsKey }),
  });
}

export function RenameDialog({
  item,
  rename,
}: {
  item: Item;
  rename: (id: number, name: string) => Promise<Item>;
}) {
  const [open, setOpen] = React.useState(false);
  const [name, setName] = React.useState(item.name);
  const mutation = useRenameItem(rename);
  const inputId = React.useId();

  function onSubmit(e: React.FormEvent) {
    e.preventDefault();
    mutation.mutate({ id: item.id, name: name.trim() });
    setOpen(false);
  }

  return (
    <>
      <Dialog open={open} onOpenChange={(o) => { setOpen(o); if (o) setName(item.name); }}>
        <DialogTrigger asChild>
          <Button variant="outline">Rename</Button>
        </DialogTrigger>
        <DialogContent>
          <form onSubmit={onSubmit}>
            <DialogHeader>
              <DialogTitle>Rename item</DialogTitle>
              <DialogDescription>Changes show immediately and roll back if saving fails.</DialogDescription>
            </DialogHeader>
            <Label htmlFor={inputId}>Name</Label>
            <Input id={inputId} value={name} onChange={(e) => setName(e.target.value)} />
            <DialogFooter>
              <Button type="submit" disabled={!name.trim()}>Save</Button>
            </DialogFooter>
          </form>
        </DialogContent>
      </Dialog>
      {mutation.isError && <p role="alert">Rename failed. Your change was undone.</p>}
    </>
  );
}
