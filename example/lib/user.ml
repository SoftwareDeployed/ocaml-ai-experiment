type t = { email : string; name : string }

let create ~email ~name = { email; name }
let email t = t.email
let name t = t.name
