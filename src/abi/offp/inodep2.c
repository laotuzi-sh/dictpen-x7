#include <linux/module.h>
#include <linux/fs.h>
#include <linux/mm.h>
#include <linux/rwsem.h>

#define P(t, f) printk(KERN_ERR "INODEP %s.%s=%zu\n", #t, #f, offsetof(struct t, f))

static int __init inodep_init(void)
{
	printk(KERN_ERR "INODEP BEGIN\n");
	printk(KERN_ERR "INODEP sizeof(inode)=%zu\n", sizeof(struct inode));
	printk(KERN_ERR "INODEP sizeof(rw_semaphore)=%zu\n", sizeof(struct rw_semaphore));
	printk(KERN_ERR "INODEP sizeof(address_space)=%zu\n", sizeof(struct address_space));
	printk(KERN_ERR "INODEP sizeof(spinlock_t)=%zu\n", sizeof(spinlock_t));
	P(inode, i_state);
	P(inode, i_rwsem);
	P(inode, i_hash);
	P(inode, i_io_list);
	P(inode, i_lru);
	P(inode, i_sb_list);
	P(inode, i_dentry);
	P(inode, i_count);
	P(inode, i_writecount);
	P(inode, i_data);
	printk(KERN_ERR "INODEP END\n");
	return -EINVAL;
}
module_init(inodep_init);
MODULE_LICENSE("GPL");
