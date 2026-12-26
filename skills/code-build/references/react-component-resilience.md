# React Component Resilience

Apply this to React web code that adds or changes a component, provider, or
hook. A component can work on its own page and still break when it is server
rendered, used twice, hidden, or shown in another window. Apply only the
sections that match how the project runs. A client-only app needs no server
rendering fix, and an app without Server Components needs no serialization fix.
Check the installed React and framework versions before using an API named here.

## Rendering on the server

- Do not read `window`, `document`, `localStorage`, or `navigator` while
  rendering, including in a `useState` initializer. `"use client"` does not
  prevent this: client components also render on the server.
- Render the same first output on the server and the client. Read a browser value
  in an effect, or through `useSyncExternalStore` with a `getServerSnapshot` that
  returns the same value on both sides.
- Reading a saved preference in an effect shows the default first. When that flash
  matters, such as for a theme, prefer a cookie the server can read. Otherwise set
  the class or attribute with a small inline script that runs before first paint.

For an inline script:

- Allow it through the project's Content Security Policy with its existing nonce
  or hash. Do not add `unsafe-inline`.
- Keep the script static. When it must contain a value, serialize it with
  `JSON.stringify` and escape `<` as `\u003c`. Never insert user input directly.
- Check a stored value against the allowed values, and catch storage errors.
- Put `suppressHydrationWarning` only on the element the script changes. It covers
  one level and does not repair a mismatch.

## More than one copy on a page

Create DOM IDs with `useId()` instead of a fixed string, so that labels,
`aria-*` references, and scripts target the right copy. Do not use it for list
keys. It is not available in async Server Components; accept an `id` prop there or
move the markup into a component that can call it. Separate React roots on one
page need different `identifierPrefix` values.

## Passing data to children

Do not inject props with `React.Children` and `cloneElement`. A child may be a
lazy component, a wrapper, or output from a Server Component, so the prop can fail
to reach its target. Use context, a render prop, or an explicit prop. Server
Components cannot read context; pass them explicit props.

## Server Components

- When several components need the same data in one request, wrap the read in
  `cache()` at module scope and share that function. Pass primitive arguments,
  because a new object is a cache miss. It lasts for one server request and does
  not replace a cross-request cache.
- Every prop passed to a client component is sent to the browser, even when it is
  never displayed. Select the needed fields on the server instead of passing a
  whole user, session, or database record.
- React's taint APIs are experimental, and a copied object loses its protection.
  Use them only as an extra safeguard after selecting fields, and only when the
  user authorizes an experimental API.

## Another window or document

A component rendered into an iframe or a pop-out window receives events from that
document, not from the global `window`. When the component supports this, use
`ref.current.ownerDocument` and its `defaultView` for listeners, measurements,
and focus. A portal within the same document does not need this. Release these
listeners as described in [React effect cleanup](react-effect-cleanup.md).

## Hidden content

When a component can be inside `<Activity>`, global `<style>` rules and playing
media can stay active while it is hidden, even if the component has no effect.
Apply the hidden content section of [React effect cleanup](react-effect-cleanup.md).

## State that must persist

Use `useMemo` only to save work. React can discard a memoized value, so code must
stay correct when it is recalculated. Keep random values and anything else that
must survive in state. Use `useId()` for DOM IDs.

A lazy state initializer suits a random value only when the component is not
server rendered. Otherwise it runs once on the server and again in the browser,
and the two values differ. Generate the value on the server and pass it as a prop,
or set it in an effect after mount.

## View transitions

When the project already uses `<ViewTransition>`, wrap the state update in
`startTransition`; a plain update does not animate. Do not add it otherwise.

## Verify

Test the conditions that apply:

- Load the route directly from a production build, then check for hydration
  warnings and a flash of the wrong state.
- Render two copies on one page and operate each one.
- Search the page source and Server Component response for fields that must stay
  on the server.
- Render the component inside `<Activity>`, both starting hidden and hidden after
  being visible, and check that its styles and media are inactive.
- Open the component in the iframe or pop-out window and use its shortcuts.
